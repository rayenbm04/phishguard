# Image of the decision model service, for any Docker host (amd64 or arm64, e.g. Oracle Ampere).
# See deploy/oracle/ for a complete HTTPS deployment.
FROM python:3.11-slim

RUN useradd -m -u 1000 user
USER user
ENV HOME=/home/user PATH=/home/user/.local/bin:$PATH HF_HOME=/home/user/.cache/huggingface
WORKDIR /home/user/app
# Model cache (a Docker volume is mounted here, so the model is downloaded once).
RUN mkdir -p $HF_HOME

# PyTorch for CPU (much smaller than the default GPU build).
RUN pip install --no-cache-dir torch --index-url https://download.pytorch.org/whl/cpu
COPY --chown=user requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt gradio
COPY --chown=user app.py .

EXPOSE 7860
CMD ["python", "app.py"]
