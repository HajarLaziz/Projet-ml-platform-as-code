FROM python:3.12-slim
ENV PIP_DEFAULT_TIMEOUT=300 PIP_RETRIES=10 PIP_DISABLE_PIP_VERSION_CHECK=1
RUN pip install --no-cache-dir mlflow==3.1.1 psycopg2-binary==2.9.10 boto3==1.38.46
RUN pip install --no-cache-dir "sqlalchemy==2.0.59"
RUN useradd -u 10001 -m mlflow
USER 10001
WORKDIR /home/mlflow
EXPOSE 5000

