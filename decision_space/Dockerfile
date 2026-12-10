# For a Docker host (Docker Spaces are paid on Hugging Face; the free Space uses the Gradio SDK).
FROM python:3.11-slim

RUN useradd -m -u 1000 user
USER user
ENV HOME=/home/user PATH=/home/user/.local/bin:$PATH HF_HOME=/home/user/.cache/huggingface
WORKDIR /home/user/app

# PyTorch for CPU (much smaller than the default GPU build).
RUN pip install --no-cache-dir torch --index-url https://download.pytorch.org/whl/cpu
COPY --chown=user requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt gradio
COPY --chown=user app.py .

EXPOSE 7860
CMD ["python", "app.py"]
