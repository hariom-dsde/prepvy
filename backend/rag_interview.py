import os
import json
import time
import numpy as np
from dotenv import load_dotenv
from fastapi import UploadFile, HTTPException
from pydantic import BaseModel
from pypdf import PdfReader
from sklearn.metrics.pairwise import cosine_similarity
from google import genai
from google.genai import types
from google.genai.errors import ServerError, ClientError

load_dotenv()

client = genai.Client(
    api_key=os.getenv("GEMINI_API_KEY"),
    http_options=types.HttpOptions(api_version="v1beta"),
)

SESSION_STORE = {
    "role": "Data Scientist / AI Engineer",
    "chunks": [],
    "embeddings": None,
    "history": [],
    "evaluations": [],
}

MODELS_FALLBACK = ["gemini-2.5-flash", "gemini-3.5-flash-lite", "gemini-2.5-pro"]


class EvaluationSchema(BaseModel):
    score: int
    strengths: str
    missing_concepts: str
    ideal_answer_tip: str
    next_question: str


class FinalSummarySchema(BaseModel):
    overall_verdict: str
    top_strengths: str
    key_improvements: str
    eye_contact_feedback: str


class SprintQuestionSchema(BaseModel):
    question: str
    options: list[str]
    correct_index: int
    explanation: str


class DailySprintSchema(BaseModel):
    topic: str
    questions: list[SprintQuestionSchema]


def generate_resilient(
    contents: str, config: types.GenerateContentConfig | None = None
):
    last_err = None
    for model_name in MODELS_FALLBACK:
        for attempt in range(2):
            try:
                return client.models.generate_content(
                    model=model_name,
                    contents=contents,
                    config=config,
                )
            except ServerError as e:
                last_err = e
                time.sleep(1.5 * (attempt + 1))
            except ClientError as e:
                if e.code == 404:
                    last_err = e
                    break
                elif e.code == 429:
                    last_err = e
                    time.sleep(1.5)
                else:
                    raise
    raise HTTPException(
        status_code=503,
        detail=f"Gemini busy across fallback models: {last_err}",
    )


def chunk_text(text: str, size: int = 400, overlap: int = 80) -> list[str]:
    words = text.split()
    chunks = []
    for i in range(0, len(words), size - overlap):
        chunk = " ".join(words[i : i + size])
        if chunk:
            chunks.append(chunk)
    return chunks


def get_embeddings(texts: list[str]) -> np.ndarray:
    res = client.models.embed_content(
        model="gemini-embedding-001",
        contents=texts,
    )
    return np.array([e.values for e in res.embeddings])


def extract_pdf_text(upload: UploadFile | None) -> str:
    if upload is None:
        return ""
    reader = PdfReader(upload.file)
    return "\n".join(page.extract_text() or "" for page in reader.pages).strip()


def initialize_session(
    role: str, jd_text: str, resume_file: UploadFile | None, file: UploadFile | None
) -> dict:
    resume_text = extract_pdf_text(resume_file) or extract_pdf_text(file)
    combined_docs = "\n\n".join(
        part
        for part in [
            f"RESUME:\n{resume_text}" if resume_text else "",
            f"JOB DESCRIPTION:\n{jd_text.strip()}" if jd_text.strip() else "",
        ]
        if part
    )

    if not combined_docs:
        combined_docs = (
            f"Target Role: {role}. Core areas: Python, SQL, Machine Learning, "
            "Data Engineering, Backend APIs, System Design, and Project Architecture."
        )

    chunks = chunk_text(combined_docs)
    embeddings = get_embeddings(chunks)

    SESSION_STORE["role"] = role
    SESSION_STORE["chunks"] = chunks
    SESSION_STORE["embeddings"] = embeddings
    SESSION_STORE["history"] = []
    SESSION_STORE["evaluations"] = []

    first_question = (
        f"Welcome! Let's get started for the {role} role. "
        "Tell me a bit about yourself, your core technical stack, and walk me through "
        "the key project you are most proud of building."
    )
    return {
        "status": "indexed",
        "chunks": len(chunks),
        "resume_loaded": bool(resume_text),
        "round_number": 1,
        "question": first_question,
    }


def evaluate_answer(question: str, answer: str) -> dict:
    prospective_history = SESSION_STORE["history"] + [
        {"question": question, "answer": answer}
    ]
    turn_number = len(prospective_history)

    context = ""
    if SESSION_STORE["embeddings"] is not None and len(SESSION_STORE["chunks"]) > 0:
        q_emb = get_embeddings([question + " " + answer])
        scores = cosine_similarity(q_emb, SESSION_STORE["embeddings"])[0]
        context = "\n---\n".join(
            SESSION_STORE["chunks"][i] for i in np.argsort(scores)[::-1][:3]
        )

    history_text = "\n".join(
        f"Round {idx + 1} Q: {item['question']}\nRound {idx + 1} A: {item['answer']}"
        for idx, item in enumerate(prospective_history)
    )

    if turn_number == 1:
        stage_instruction = (
            "This was Round 1 (Introduction & Project Overview). "
            "For `next_question`, pick the specific project the candidate just mentioned "
            "(or a prominent project from their Resume context if they skipped projects) "
            "and ask a deep technical question about its architecture, data flow, or trade-offs."
        )
    elif turn_number == 2:
        stage_instruction = (
            "This was Round 2 (Project Deep-Dive). "
            "For `next_question`, ask a tough follow-up probing a failure mode, bottleneck, "
            "or design choice inside that same project based on what they just explained."
        )
    else:
        stage_instruction = (
            f"This was Round {turn_number} (Technical Cross-Examination). "
            "For `next_question`, connect a technical claim from their previous answer "
            "with a specific skill or tool listed in their Resume/JD context."
        )

    prompt = (
        f"You are a realistic, sharp technical interviewer hiring for: {SESSION_STORE['role']}.\n\n"
        f"Retrieved Resume & JD Context:\n{context}\n\n"
        f"Interview Transcript So Far:\n{history_text}\n\n"
        f"Stage Instruction: {stage_instruction}\n\n"
        "Grade the candidate's latest answer from 1 to 10, highlight concrete strengths, "
        "point out missing technical details, give a crisp tip for an ideal answer, "
        "and generate the exact next interview question."
    )

    resp = generate_resilient(
        contents=prompt,
        config=types.GenerateContentConfig(
            response_mime_type="application/json",
            response_schema=EvaluationSchema,
        ),
    )

    eval_data = json.loads(resp.text)
    SESSION_STORE["history"] = prospective_history
    SESSION_STORE["evaluations"].append(
        {
            "round": turn_number,
            "question": question,
            "answer": answer,
            "score": eval_data["score"],
            "strengths": eval_data["strengths"],
            "missing_concepts": eval_data["missing_concepts"],
            "ideal_answer_tip": eval_data["ideal_answer_tip"],
        }
    )

    return {
        "round_number": turn_number + 1,
        "next_question": eval_data["next_question"],
    }


def build_final_scorecard(look_away_count: int, total_checks: int) -> dict:
    evals = SESSION_STORE["evaluations"]
    if not evals:
        raise HTTPException(status_code=400, detail="No answered rounds to score yet.")

    avg_score = round(sum(e["score"] for e in evals) / len(evals), 1)
    away_ratio = round((look_away_count / max(total_checks, 1)) * 100, 1)

    rounds_digest = "\n".join(
        f"Round {e['round']} (Score {e['score']}/10) - Q: {e['question']} | "
        f"Strengths: {e['strengths']} | Missing: {e['missing_concepts']}"
        for e in evals
    )

    prompt = (
        f"Role Interviewed For: {SESSION_STORE['role']}\n"
        f"Average Technical Score: {avg_score}/10 across {len(evals)} rounds.\n"
        f"Webcam Attention Metrics: Candidate looked away from screen {look_away_count} times "
        f"out of {total_checks} checks ({away_ratio}% distraction rate).\n\n"
        f"Round-by-Round Breakdown:\n{rounds_digest}\n\n"
        "Write a concise final hiring panel verdict, top strengths, key technical areas to improve, "
        "and direct feedback on their camera focus/eye contact."
    )

    resp = generate_resilient(
        contents=prompt,
        config=types.GenerateContentConfig(
            response_mime_type="application/json",
            response_schema=FinalSummarySchema,
        ),
    )

    summary = json.loads(resp.text)
    return {
        "role": SESSION_STORE["role"],
        "total_rounds": len(evals),
        "average_score": avg_score,
        "look_away_count": look_away_count,
        "total_checks": total_checks,
        "summary": summary,
        "rounds": evals,
    }


def generate_daily_sprint(topic: str) -> dict:
    clean_topic = topic.strip() or "Mixed (Python, SQL, ML & System Design)"
    prompt = (
        f"Generate exactly 5 sharp, campus-placement and SDE/Data Science interview-level "
        f"multiple-choice questions on the topic: {clean_topic}.\n"
        "Rules:\n"
        "- Each question must test practical debugging, edge cases, query optimization, "
        "or architectural trade-offs—avoid trivial textbook definitions.\n"
        "- Provide exactly 4 concise answer choices in `options`.\n"
        "- Set `correct_index` (0, 1, 2, or 3) accurately.\n"
        "- Provide a crisp 1-2 sentence `explanation` explaining why the right answer works."
    )

    resp = generate_resilient(
        contents=prompt,
        config=types.GenerateContentConfig(
            response_mime_type="application/json",
            response_schema=DailySprintSchema,
        ),
    )

    data = json.loads(resp.text)
    questions = data.get("questions", [])[:5]
    for q in questions:
        opts = q.get("options", [])
        idx = int(q.get("correct_index", 0))
        if idx < 0 or idx >= len(opts):
            q["correct_index"] = 0

    return {
        "topic": clean_topic,
        "questions": questions,
    }