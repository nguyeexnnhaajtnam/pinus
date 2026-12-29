from collections.abc import Callable
from contextlib import closing

import boto3
from botocore.config import Config
from botocore.exceptions import BotoCoreError, ClientError

from app.core.settings import Settings


class StorageUnavailable(Exception):
    pass


class InvalidMedia(Exception):
    pass


def call[T](operation: Callable[..., T], **kwargs) -> T:
    try:
        return operation(**kwargs)
    except (BotoCoreError, ClientError) as exc:
        raise StorageUnavailable from exc


class Storage:
    def __init__(self, settings: Settings):
        if not settings.media_bucket:
            raise StorageUnavailable
        self.bucket = settings.media_bucket
        explicit = {}
        if settings.media_access_key and settings.media_secret_key:
            explicit = {
                "aws_access_key_id": settings.media_access_key.get_secret_value(),
                "aws_secret_access_key": settings.media_secret_key.get_secret_value(),
            }
        try:
            self.client = boto3.client(
                "s3",
                region_name=settings.media_region,
                endpoint_url=str(settings.media_endpoint)
                if settings.media_endpoint
                else None,
                config=Config(
                    signature_version="s3v4",
                    s3={"addressing_style": "path"},
                    connect_timeout=3,
                    read_timeout=8,
                    retries={"total_max_attempts": 2},
                ),
                **explicit,
            )
        except BotoCoreError as exc:
            raise StorageUnavailable from exc

    def authorise_upload(self, key: str, mime: str, size: int, seconds: int) -> str:
        return call(
            self.client.generate_presigned_url,
            ClientMethod="put_object",
            Params={
                "Bucket": self.bucket,
                "Key": key,
                "ContentType": mime,
                "ContentLength": size,
            },
            ExpiresIn=seconds,
        )

    def snapshot(self, key: str, size: int) -> bytes:
        try:
            result = self.client.get_object(Bucket=self.bucket, Key=key)
            with closing(result["Body"]) as stream:
                if result["ContentLength"] != size:
                    raise InvalidMedia
                data = stream.read(size + 1)
                if len(data) != size:
                    raise InvalidMedia
                return data
        except ClientError as exc:
            if exc.response.get("Error", {}).get("Code") in {
                "NoSuchKey",
                "404",
                "NotFound",
            }:
                raise InvalidMedia from exc
            raise StorageUnavailable from exc
        except BotoCoreError as exc:
            raise StorageUnavailable from exc

    def store(self, key: str, data: bytes, mime: str) -> None:
        call(
            self.client.put_object,
            Bucket=self.bucket,
            Key=key,
            Body=data,
            ContentType=mime,
        )

    def access(self, key: str, seconds: int) -> str:
        return call(
            self.client.generate_presigned_url,
            ClientMethod="get_object",
            Params={"Bucket": self.bucket, "Key": key},
            ExpiresIn=seconds,
        )

    def delete(self, key: str) -> None:
        call(self.client.delete_object, Bucket=self.bucket, Key=key)
