import os
import time

from worker.inference import InferenceService
from worker.queue import QueueClient
from worker.storage import StorageClient


def _required_env(name: str) -> str:
    value = os.getenv(name)
    if not value:
        raise RuntimeError(f"Missing required environment variable: {name}")
    return value


def run() -> None:
    region = os.getenv("AWS_REGION")
    ingest_queue_url = _required_env("INGEST_QUEUE_URL")
    stage2_queue_url = _required_env("STAGE2_QUEUE_URL")
    results_table = _required_env("RESULTS_TABLE_NAME")
    confidence_threshold = float(os.getenv("CONFIDENCE_THRESHOLD", "0.60"))
    work_dir = os.getenv("WORK_DIR", "/tmp/onii-worker")

    model_stage1 = os.getenv("MODEL_STAGE1", "yolov8n.pt")
    model_stage2 = os.getenv("MODEL_STAGE2", "yolov8m.pt")

    queue_client = QueueClient(region_name=region)
    storage_client = StorageClient(results_table_name=results_table, region_name=region)
    inference = InferenceService(model_stage1=model_stage1, model_stage2=model_stage2)

    print("Worker started: polling stage2 then ingest queue.")

    while True:
        handled = False
        for queue_url, stage in ((stage2_queue_url, "stage2"), (ingest_queue_url, "stage1")):
            job = queue_client.receive_video_job(queue_url)
            if not job:
                continue

            handled = True
            print(f"Processing {job.video_id} at {stage}")
            video_path = storage_client.download_video(job, work_dir=work_dir)
            result = inference.run(stage=stage, video_path=video_path)
            storage_client.persist_detection(job, stage=stage, result=result)

            if stage == "stage1" and inference.should_escalate(result, confidence_threshold):
                queue_client.send_raw_message(stage2_queue_url, job.raw_message_body)
                print(f"Escalated {job.video_id} to stage2 queue")

            queue_client.delete_message(queue_url=queue_url, receipt_handle=job.receipt_handle)

        if not handled:
            time.sleep(2)


if __name__ == "__main__":
    run()
