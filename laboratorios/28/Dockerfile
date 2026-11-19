FROM python:3-slim
RUN useradd --system --no-create-home app
WORKDIR /app
COPY app.py .
USER app
EXPOSE 5000
CMD ["python", "app.py"]
