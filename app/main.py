import hashlib
import json
from typing import Any

from fastapi import FastAPI, HTTPException
from pydantic import BaseModel

app = FastAPI(
    title="MD5 Validation API",
    description="Valida que un MD5 corresponda al payload JSON enviado.",
    version="1.0.0",
)


class ValidateRequest(BaseModel):
    payload: Any
    md5: str

    model_config = {
        "json_schema_extra": {
            "examples": [
                {"payload": {"user": "gianluca", "id": 1}, "md5": "..."}
            ]
        }
    }


def compute_md5(data: Any) -> str:
    # JSON normalizado: claves ordenadas, sin espacios. Así el hash no
    # depende de cómo el cliente serialice el objeto.
    normalized = json.dumps(data, sort_keys=True, separators=(",", ":"), ensure_ascii=False)
    return hashlib.md5(normalized.encode("utf-8")).hexdigest()


@app.get("/health", tags=["monitoring"])
def health():
    return {"status": "ok"}


@app.post(
    "/validate-md5",
    tags=["validation"],
    responses={
        200: {"description": "MD5 válido"},
        422: {"description": "MD5 no coincide con el payload"},
    },
)
def validate_md5(body: ValidateRequest):
    calculated = compute_md5(body.payload)
    expected = body.md5.strip().lower()

    if calculated != expected:
        raise HTTPException(
            status_code=422,
            detail={
                "error": "md5 mismatch",
                "expected": expected,
                "calculated": calculated,
            },
        )

    return {"md5": calculated, "valid": True}
