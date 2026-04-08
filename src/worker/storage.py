import os
from datetime import datetime, timezone
from typing import Any, Optional

import boto3

from worker.models import DetectionResult, VideoJob


class StorageClient:
    def __init__(self, results_table_name: str, region_name: Optional[str] = None) -> None:
        self.s3 = boto3.client("s3", region_name=region_name)
        self.dynamodb = boto3.resource("dynamodb", region_name=region_name)
        self.results_table = self.dynamodb.Table(results_table_name)

    def download_video(self, job: VideoJob, work_dir: str) -> str:
        os.makedirs(work_dir, exist_ok=True)
        local_path = os.path.join(work_dir, job.key.replace("/", "_"))
        self.s3.download_file(job.bucket, job.key, local_path)
        return local_path

    def persist_detection(
        self, job: VideoJob, stage: str, result: DetectionResult, extra: Optional[dict[str, Any]] = None
    ) -> None:
        payload = {
            "videoId": job.video_id,
            "analysisStage": stage,
            "updatedAt": datetime.now(tz=timezone.utc).isoformat(),
            "confidence": result.confidence,
            "peopleCount": result.people_count,
            "products": result.products,
            "debug": result.debug,
        }
        if extra:
            payload["extra"] = extra
        self.results_table.put_item(Item=payload)
