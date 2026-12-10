import os
import boto3
import joblib
import mlflow
import mlflow.sklearn
from sklearn.datasets import load_iris
from sklearn.ensemble import RandomForestClassifier
from sklearn.metrics import accuracy_score, f1_score
from sklearn.model_selection import train_test_split

X, y = load_iris(return_X_y=True)
Xtr, Xte, ytr, yte = train_test_split(
    X, y, test_size=0.2, random_state=42, stratify=y)

mlflow.set_experiment(os.environ.get("MLFLOW_EXPERIMENT", "team-test-experiment"))
with mlflow.start_run() as run:
    model = RandomForestClassifier(n_estimators=100, random_state=42)
    model.fit(Xtr, ytr)
    pred = model.predict(Xte)
    acc = accuracy_score(yte, pred)
    f1 = f1_score(yte, pred, average="macro")
    mlflow.log_param("n_estimators", 100)
    mlflow.log_metric("accuracy", acc)
    mlflow.log_metric("f1_macro", f1)
    mlflow.sklearn.log_model(model, "model")
    joblib.dump(model, "model.joblib")
    mlflow.log_artifact("model.joblib")

    bucket = os.environ["MODEL_BUCKET"]
    key = "models/iris/%s/model.joblib" % run.info.run_id
    s3 = boto3.client("s3", endpoint_url=os.environ["S3_ENDPOINT"])
    s3.upload_file("model.joblib", bucket, key)
    print("RUN_ID=%s" % run.info.run_id)
    print("ACCURACY=%s F1_MACRO=%s" % (acc, f1))
    print("MODEL_URI=s3://%s/%s" % (bucket, key))
