from __future__ import annotations

from dataclasses import asdict
from typing import Optional

import cv2
from ultralytics import YOLO

from worker.models import DetectionResult


class InferenceService:
    def __init__(self, model_stage1: str = "yolov8n.pt", model_stage2: str = "yolov8m.pt") -> None:
        self.model_stage1 = YOLO(model_stage1)
        self.model_stage2 = YOLO(model_stage2)

    def _sample_frames(self, video_path: str, target_frames: int) -> list:
        cap = cv2.VideoCapture(video_path)
        total_frames = int(cap.get(cv2.CAP_PROP_FRAME_COUNT))
        if total_frames <= 0:
            cap.release()
            return []

        step = max(total_frames // max(target_frames, 1), 1)
        frames = []
        idx = 0

        while cap.isOpened() and len(frames) < target_frames:
            cap.set(cv2.CAP_PROP_POS_FRAMES, idx)
            ok, frame = cap.read()
            if not ok:
                break
            frames.append(frame)
            idx += step

        cap.release()
        return frames

    def _run_model(self, model: YOLO, video_path: str, target_frames: int) -> DetectionResult:
        frames = self._sample_frames(video_path, target_frames=target_frames)
        if not frames:
            return DetectionResult(
                confidence=0.0,
                people_count=0,
                products=[],
                debug={"reason": "no_frames"},
            )

        people = 0
        products = set()
        confidences = []

        for frame in frames:
            predictions = model.predict(frame, verbose=False)
            for pred in predictions:
                names = pred.names
                for box in pred.boxes:
                    cls_idx = int(box.cls.item())
                    conf = float(box.conf.item())
                    label = names.get(cls_idx, str(cls_idx))
                    confidences.append(conf)
                    if label == "person":
                        people += 1
                    else:
                        products.add(label)

        avg_conf = sum(confidences) / len(confidences) if confidences else 0.0
        return DetectionResult(
            confidence=avg_conf,
            people_count=people,
            products=sorted(products),
            debug={"framesAnalyzed": len(frames)},
        )

    def run(self, stage: str, video_path: str) -> DetectionResult:
        if stage == "stage2":
            return self._run_model(self.model_stage2, video_path, target_frames=24)
        return self._run_model(self.model_stage1, video_path, target_frames=8)

    @staticmethod
    def should_escalate(result: DetectionResult, confidence_threshold: float) -> bool:
        return result.confidence < confidence_threshold or len(result.products) == 0

    @staticmethod
    def as_dict(result: DetectionResult) -> dict:
        return asdict(result)
