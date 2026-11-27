import os
import math
import base64
import urllib.request
import cv2
import numpy as np

_YUNET_PATH = os.path.join(
    os.path.dirname(__file__), "face_detection_yunet_2023mar.onnx"
)
if not os.path.exists(_YUNET_PATH):
    urllib.request.urlretrieve(
        "https://github.com/opencv/opencv_zoo/raw/main/models/face_detection_yunet/face_detection_yunet_2023mar.onnx",
        _YUNET_PATH,
    )

_FACE_DETECTOR = cv2.FaceDetectorYN.create(
    model=_YUNET_PATH,
    config="",
    input_size=(320, 240),
    score_threshold=0.78,
    nms_threshold=0.3,
    top_k=1,
)


def evaluate_frame_gaze(image_base64: str) -> dict:
    raw_b64 = image_base64.split(",")[-1]
    img_bytes = base64.b64decode(raw_b64)
    np_arr = np.frombuffer(img_bytes, np.uint8)
    frame = cv2.imdecode(np_arr, cv2.IMREAD_COLOR)

    if frame is None:
        return {
            "status": "no_face",
            "face_visible": False,
            "looking_away": False,
            "reason": "Waiting for camera frame...",
        }

    gray = cv2.cvtColor(frame, cv2.COLOR_BGR2GRAY)
    brightness = float(np.mean(gray))

    if brightness < 50.0:
        return {
            "status": "low_light",
            "face_visible": False,
            "looking_away": False,
            "reason": "Low lighting — turn on a light",
        }

    h_img, w_img = frame.shape[:2]
    _FACE_DETECTOR.setInputSize((w_img, h_img))
    _, faces = _FACE_DETECTOR.detect(frame)

    if faces is None or len(faces) == 0:
        return {
            "status": "no_face",
            "face_visible": False,
            "looking_away": False,
            "reason": "Face not visible — center your face",
        }

    face = faces[0]
    x, y, w, h = float(face[0]), float(face[1]), float(face[2]), float(face[3])
    rx, ry = float(face[4]), float(face[5])
    lx, ly = float(face[6]), float(face[7])
    nx, ny = float(face[8]), float(face[9])
    rmx, rmy = float(face[10]), float(face[11])
    lmx, lmy = float(face[12]), float(face[13])

    if (
        nx < w_img * 0.08
        or nx > w_img * 0.92
        or ny < h_img * 0.08
        or ny > h_img * 0.92
    ):
        return {
            "status": "no_face",
            "face_visible": False,
            "looking_away": False,
            "reason": "Keep full face inside camera frame",
        }

    cx = (x + w / 2.0) / w_img
    cy = (y + h / 2.0) / h_img

    tilt_deg = abs(math.degrees(math.atan2(ly - ry, max(lx - rx, 1.0))))
    if tilt_deg > 11.0:
        return {
            "status": "looking_away",
            "face_visible": True,
            "looking_away": True,
            "center_x": round(cx, 3),
            "center_y": round(cy, 3),
            "reason": "Head tilted — keep head straight",
        }

    span_x = max(lx - rx, 1.0)
    yaw_pos = (nx - rx) / span_x
    if yaw_pos < 0.34 or yaw_pos > 0.66:
        return {
            "status": "looking_away",
            "face_visible": True,
            "looking_away": True,
            "center_x": round(cx, 3),
            "center_y": round(cy, 3),
            "reason": "Face turned away from screen",
        }

    upper_y = (ry + ly) / 2.0
    lower_y = (rmy + lmy) / 2.0
    span_y = max(lower_y - upper_y, 1.0)
    pitch_pos = (ny - upper_y) / span_y
    if pitch_pos < 0.34 or pitch_pos > 0.70:
        return {
            "status": "looking_away",
            "face_visible": True,
            "looking_away": True,
            "center_x": round(cx, 3),
            "center_y": round(cy, 3),
            "reason": "Head tilted up/down — face screen",
        }

    return {
        "status": "good",
        "face_visible": True,
        "looking_away": False,
        "center_x": round(cx, 3),
        "center_y": round(cy, 3),
        "reason": "Face position: Good",
    }