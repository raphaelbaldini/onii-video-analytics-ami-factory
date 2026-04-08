from dataclasses import dataclass
from typing import Any


@dataclass(frozen=True)
class VideoJob:
    bucket: str
    key: str
    receipt_handle: str
    raw_message_body: str

    @property
    def video_id(self) -> str:
        return f"{self.bucket}/{self.key}"


@dataclass(frozen=True)
class DetectionResult:
    confidence: float
    people_count: int
    products: list[str]
    debug: dict[str, Any]
