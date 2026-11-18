FROM python:3.14.10-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY app.py mensaje.txt ./
USER nobody
CMD ["python", "app.py"]
