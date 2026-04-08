import json
from typing import Optional

import boto3

from worker.models import VideoJob


class QueueClient:
    def __init__(self, region_name: Optional[str] = None) -> None:
        self.sqs = boto3.client("sqs", region_name=region_name)

    def receive_video_job(self, queue_url: str) -> Optional[VideoJob]:
        response = self.sqs.receive_message(
            QueueUrl=queue_url,
            MaxNumberOfMessages=1,
            WaitTimeSeconds=20,
            VisibilityTimeout=300,
        )
        messages = response.get("Messages", [])
        if not messages:
            return None

        msg = messages[0]
        body = json.loads(msg["Body"])
        record = body["Records"][0]

        return VideoJob(
            bucket=record["s3"]["bucket"]["name"],
            key=record["s3"]["object"]["key"],
            receipt_handle=msg["ReceiptHandle"],
            raw_message_body=msg["Body"],
        )

    def delete_message(self, queue_url: str, receipt_handle: str) -> None:
        self.sqs.delete_message(QueueUrl=queue_url, ReceiptHandle=receipt_handle)

    def send_raw_message(self, queue_url: str, raw_message_body: str) -> None:
        self.sqs.send_message(QueueUrl=queue_url, MessageBody=raw_message_body)
