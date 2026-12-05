import logging
import os

import httpx
from fastapi import APIRouter, Depends, HTTPException, Request
from firebase_admin import firestore

from app.dependencies.auth import get_current_user

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/api/profile", tags=["profile"])

IMAGEKIT_UPLOAD_URL = "https://upload.imagekit.io/api/v1/files/upload"
IMAGEKIT_DELETE_URL = "https://api.imagekit.io/v1/files/{file_id}"
IMAGEKIT_FOLDER = "/profile-pictures"

MAX_IMAGE_BYTES = 2 * 1024 * 1024
ALLOWED_TYPES = {"image/jpeg": "jpg", "image/png": "png", "image/webp": "webp"}


def _matches_type(data: bytes, content_type: str) -> bool:
    """Check the real file header, not just the type the client claims."""
    if content_type == "image/jpeg":
        return data.startswith(b"\xff\xd8\xff")
    if content_type == "image/png":
        return data.startswith(b"\x89PNG\r\n\x1a\n")
    if content_type == "image/webp":
        return data[:4] == b"RIFF" and data[8:12] == b"WEBP"
    return False


@router.post("/image")
async def upload_profile_image(
    request: Request,
    user: dict = Depends(get_current_user),
):
    """Store the signed-in user's profile picture on ImageKit.

    The body is the raw image; Content-Type is image/jpeg, image/png or
    image/webp. Works for candidates and admins alike.
    """
    private_key = os.getenv("IMAGEKIT_PRIVATE_KEY")
    if not private_key:
        raise HTTPException(
            status_code=500, detail="Image storage is not configured on the server."
        )

    content_type = request.headers.get("content-type", "").split(";")[0].strip().lower()
    extension = ALLOWED_TYPES.get(content_type)
    if not extension:
        raise HTTPException(status_code=415, detail="Use a JPG, PNG or WebP image.")

    declared = request.headers.get("content-length")
    if declared and declared.isdigit() and int(declared) > MAX_IMAGE_BYTES:
        raise HTTPException(status_code=413, detail="Image must not exceed 2 MB.")

    data = await request.body()
    if not data:
        raise HTTPException(status_code=400, detail="The image is empty.")
    if len(data) > MAX_IMAGE_BYTES:
        raise HTTPException(status_code=413, detail="Image must not exceed 2 MB.")
    if not _matches_type(data, content_type):
        raise HTTPException(status_code=400, detail="The file is not a valid image.")

    uid = user["uid"]
    user_ref = firestore.client().collection("users").document(uid)
    old_file_id = (user_ref.get().to_dict() or {}).get("photoFileId")

    try:
        async with httpx.AsyncClient(timeout=60) as client:
            response = await client.post(
                IMAGEKIT_UPLOAD_URL,
                auth=(private_key, ""),
                data={
                    "fileName": f"{uid}.{extension}",
                    "folder": IMAGEKIT_FOLDER,
                    "useUniqueFileName": "true",
                },
                files={"file": (f"{uid}.{extension}", data, content_type)},
            )
    except httpx.HTTPError as error:
        detail=f"Could not reach image storage ({type(error).__name__}).",
        logger.exception("ImageKit upload failed for %s", uid)
        raise HTTPException(
            status_code=502, detail="Could not reach the image storage service."
        ) from error

    if response.status_code != 200:
        logger.error("ImageKit rejected upload: %s %s", response.status_code, response.text)
        raise HTTPException(status_code=502, detail="Image storage rejected the upload.")

    result = response.json()
    url = result.get("url")
    file_id = result.get("fileId")
    if not url or not file_id:
        raise HTTPException(status_code=502, detail="Image storage returned no URL.")

    user_ref.set(
        {
            "photoUrl": url,
            "photoFileId": file_id,
            "photoUpdatedAt": firestore.SERVER_TIMESTAMP,
        },
        merge=True,
    )

    # Remove the previous picture so old files do not pile up (best effort).
    if old_file_id and old_file_id != file_id:
        try:
            async with httpx.AsyncClient(timeout=30) as client:
                await client.delete(
                    IMAGEKIT_DELETE_URL.format(file_id=old_file_id),
                    auth=(private_key, ""),
                )
        except httpx.HTTPError:
            logger.warning("Could not delete the old profile picture %s", old_file_id)

    return {"url": url}
