# syntax=docker/dockerfile:1
# Account website: sign up and change password. Python + PyMySQL, nothing else.
FROM python:3.12-alpine
# extra CA only for building behind a TLS-inspecting proxy; harmless otherwise
RUN --mount=type=secret,id=extra_ca,required=false \
    if [ -s /run/secrets/extra_ca ]; then export PIP_CERT=/run/secrets/extra_ca; fi; \
    pip install --no-cache-dir PyMySQL==1.1.1
WORKDIR /app
COPY app.py .
USER nobody
EXPOSE 8080
CMD ["python", "-u", "app.py"]
