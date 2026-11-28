from fastapi import FastAPI, UploadFile, File, Form
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel
from vision import evaluate_frame_gaze
from rag_interview import (
    initialize_session,
    evaluate_answer,
    build_final_scorecard,
    generate_daily_sprint,
)

app = FastAPI(title="Prepvy AI Mock Interviewer")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)


class GazeFrameRequest(BaseModel):
    image_base64: str
    baseline_x: float | None = None
    baseline_y: float | None = None


class AnswerRequest(BaseModel):
    question: str
    answer: str


class FinalReportRequest(BaseModel):
    look_away_count: int = 0
    total_checks: int = 1


class DailySprintRequest(BaseModel):
    topic: str = "Mixed (Python, SQL, ML & System Design)"


@app.post("/analyze-gaze")
async def analyze_gaze(req: GazeFrameRequest):
    return evaluate_frame_gaze(req.image_base64)


@app.post("/ingest-jd")
async def start_interview(
    role: str = Form("Data Scientist / AI Engineer"),
    jd_text: str = Form(""),
    resume_file: UploadFile | None = File(None),
    file: UploadFile | None = File(None),
):
    return initialize_session(role, jd_text, resume_file, file)


@app.post("/submit-answer")
async def submit_answer(req: AnswerRequest):
    return evaluate_answer(req.question, req.answer)


@app.post("/final-scorecard")
async def get_final_scorecard(req: FinalReportRequest):
    return build_final_scorecard(req.look_away_count, req.total_checks)


@app.post("/daily-sprint")
async def create_daily_sprint(req: DailySprintRequest):
    return generate_daily_sprint(req.topic)