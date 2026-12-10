FROM python:3.12-slim
ENV PIP_DEFAULT_TIMEOUT=300 PIP_RETRIES=10 PIP_DISABLE_PIP_VERSION_CHECK=1
RUN pip install --no-cache-dir mlflow==3.1.1 "sqlalchemy==2.0.59" boto3==1.38.46 "scikit-learn==1.5.2"
RUN useradd -u 10001 -m trainer
USER 10001
WORKDIR /home/trainer
COPY train.py /home/trainer/train.py

