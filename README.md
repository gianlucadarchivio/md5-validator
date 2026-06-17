# md5-api

Challenge técnico: API REST que valida que un MD5 corresponda al contenido de
un payload JSON. Python + FastAPI atrás de Nginx, todo en Docker Compose.

## Requisitos

- Docker 24+ con `compose` v2
- `curl` (los scripts lo usan)
- Para correr los tests sin docker: Python 3.12 y `pip install -r app/requirements-dev.txt`

## Levantar

```bash
./scripts/build.sh
./scripts/start.sh
```

Por defecto queda en `http://localhost:8080`. Para cambiar el puerto:

```bash
NGINX_PORT=9000 ./scripts/start.sh
```

URLs útiles una vez arriba:

- `/docs` — Swagger UI
- `/openapi.json` — spec
- `/health`

Para frenar: `./scripts/stop.sh`. Si querés también limpiar volúmenes
y orphans, `./scripts/stop.sh --clean`.

## Healthcheck cada 5s

```bash
./scripts/healthcheck.sh
```

Loop con `curl` contra `/health`. Si falla 3 veces seguidas, sale con código 1.
Se puede tunear con `HEALTH_URL`, `HEALTH_INTERVAL`, `HEALTH_FAIL_THRESHOLD`.

## Dev mode (opcional)

```bash
./scripts/dev.sh
```

Levanta uvicorn con `--reload` y bind-monta `./app`. Cualquier cambio reinicia
el server.

## Cómo se calcula el MD5

Sobre el JSON normalizado del campo `payload`:

```python
json.dumps(payload, sort_keys=True, separators=(",", ":"))
# luego utf-8 y md5
```

Dos cosas que me importaba que funcionen:

- el orden de keys del cliente no debería cambiar el hash (lo arregla
  `sort_keys=True`)
- los espacios del JSON original tampoco (lo arregla `separators`)

El input del campo `md5` se acepta en mayúsculas o minúsculas; se normaliza
a lower antes de comparar.

Hashearlo sobre el `payload` y no sobre el body completo del request es
intencional: si lo hiciera sobre todo el body, el `md5` esperado estaría
adentro del hash que estoy validando, lo cual es circular.

Para reproducir el cálculo desde bash:

```bash
PAYLOAD='{"user":"gianluca","id":1}'
NORMALIZED=$(python3 -c "import json,sys; print(json.dumps(json.loads(sys.argv[1]), sort_keys=True, separators=(',',':')), end='')" "$PAYLOAD")
printf '%s' "$NORMALIZED" | md5sum
```

## Ejemplos

Request válido:

```bash
curl -s -X POST http://localhost:8080/validate-md5 \
  -H 'content-type: application/json' \
  -d '{
    "payload": {"user": "gianluca", "id": 1},
    "md5": "be6f843fc5a1e409de2c7d876ec88b23"
  }'
```

Respuesta:

```json
{"md5": "be6f843fc5a1e409de2c7d876ec88b23", "valid": true}
```

(El MD5 corresponde al JSON normalizado `{"id":1,"user":"gianluca"}`.)

Request inválido:

```bash
curl -i -X POST http://localhost:8080/validate-md5 \
  -H 'content-type: application/json' \
  -d '{"payload": {"a": 1}, "md5": "00000000000000000000000000000000"}'
```

HTTP 422:

```json
{
  "detail": {
    "error": "md5 mismatch",
    "expected": "00000000000000000000000000000000",
    "calculated": "..."
  }
}
```

## Tests

```bash
pip install -r app/requirements-dev.txt
pytest app/ -v
```

Cubren ambos endpoints, mismatch, independencia del orden de keys, input
en mayúsculas y un sanity check contra `hashlib` "a mano".

## Decisiones que vale aclarar

- Devuelvo `422` para el mismatch, no `400`. El JSON es sintácticamente
  válido pero semánticamente incorrecto. Encima, FastAPI ya usa 422 para
  errores de validación, así que es consistente.
- Hash sobre JSON normalizado en vez de body crudo. Hace el contrato
  independiente del cliente: cualquier proxy que reescriba espacios u
  ordene keys distinto rompería la validación si fuera literal.
- Multistage Dockerfile, usuario no-root, fs read-only, `no-new-privileges`.
  Para un challenge es overkill, pero son las cosas que cualquier escáner
  marca como hallazgo si no están.
- Nginx adelante de la API aunque podría exponerse directo. Refleja cómo
  se hace en cualquier deploy serio (TLS, rate limit, security headers,
  log uniforme, posibilidad de fan-out a varios upstreams).
- Trivy en el CI con `exit-code: 0` para que no rompa el build hoy. En prod
  lo dejaría bloqueante para `CRITICAL`.

## Limitaciones / supuestos

- El payload se asume JSON serializable. Nada de multipart ni binarios.
- Body limitado a 1 MB (`client_max_body_size` en Nginx).
- MD5 está roto criptográficamente — sirve para integridad accidental,
  no para firmas. Para algo real iría con SHA-256 + HMAC.
- No hay auth. El endpoint es público.
- El rate limit es por IP a nivel Nginx. Detrás de un LB no funciona
  hasta que se configure `real_ip` con la lista de IPs del LB.
- El health del container es trivial. En prod sumaría readiness real
  contra dependencias.

## Riesgos

- Confundir MD5 con un mecanismo de autenticación. No lo es.
- Sin auth: cualquiera con acceso a la red le pega.
- DoS por volumen de requests chicos. El rate limit de Nginx mitiga
  parcial; un WAF al frente lo cierra mejor.
- Si el payload llegara a tener PII, los logs de Nginx la capturan
  por default. Habría que redactar o no loggear bodies.

## Para producción

No es lo mismo levantar esto en una laptop que ponerlo a recibir tráfico
real. Lo principal que cambiaría:

**Deploy.** Imagen taggeada con SHA del commit (lo hace el CI) y semver
en release. Nunca `:latest` en prod. Rollback con `kubectl rollout undo`
o blue/green si es ECS/ALB.

**Observabilidad.** Logs estructurados JSON (`structlog`), no `print`.
Métricas con `prometheus-fastapi-instrumentator`. Dashboards en Grafana.
Alertas mínimas: error rate, p95 de latencia, `/health` caído. Si el
sistema crece, OTel para tracing.

**Secrets.** Hoy no hay nada que proteger; cuando aparezca, los sacaría
de un Secrets Manager (AWS SM, Vault) o de `secrets.*` en GitHub Actions.
Nunca en `.env` versionado.

**Escala.** La app es stateless y `compute_md5` es CPU-bound y barato.
Escala horizontal sin coordinación. Reemplazaría uvicorn solo por
`gunicorn -k uvicorn.workers.UvicornWorker -w N`. En k8s, HPA por CPU.

**Seguridad.** Trivy bloqueante en HIGH/CRITICAL. SBOM en cada build.
Imágenes firmadas con cosign. WAF al frente. mTLS entre Nginx y la API
si están en pods separados.

**Registry y versionado.** GHCR/ECR/Artifact Registry según cloud,
con política de retención (borrar imágenes sin uso > 90 días). Tag por
SHA siempre, semver en releases.

**Recursos.** Los límites ya están en el compose (`cpus: 0.5`, `memory:
256M`). En k8s irían como `requests` y `limits`, calibrados con datos
reales después de un soak test.

Lo único que no aplica es backup/DR — la app no tiene estado.
