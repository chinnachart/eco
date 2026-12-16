#!/bin/sh
# Runs inside the sagaeco-login image (it has mono, mcs and SagaLib.dll in /app).
mcs -nologo -r:/app/SagaLib.dll -out:/app/SmokeTest.exe /t/SmokeTest.cs >/dev/null || exit 1
cd /app && exec mono /app/SmokeTest.exe "$@"
