{{- define "team.labels" -}}
team: {{ .Values.team.name | quote }}
app.kubernetes.io/part-of: ml-platform
app.kubernetes.io/name: team-template
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end -}}

{{- define "team.validate" -}}
{{- $n := .Values.team.name -}}
{{- if ne .Values.storage.bucket (printf "team-%s" $n) -}}
{{- fail (printf "storage.bucket must be team-%s" $n) -}}
{{- end -}}
{{- if ne .Values.rbac.group (printf "team-%s" $n) -}}
{{- fail (printf "rbac.group must be team-%s" $n) -}}
{{- end -}}
{{- if not (hasPrefix (printf "team-%s-" $n) .Values.mlflow.experimentName) -}}
{{- fail (printf "mlflow.experimentName must start with team-%s-" $n) -}}
{{- end -}}
{{- end -}}
