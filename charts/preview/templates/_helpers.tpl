{{- define "preview.name" -}}
{{- default .Release.Name .Values.nameOverride | trunc 40 | trimSuffix "-" -}}
{{- end -}}

{{- define "preview.labels" -}}
app.kubernetes.io/name: {{ include "preview.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version }}
{{- with .Values.preview.pr }}
kpe.dev/pr: {{ . | quote }}
{{- end }}
{{- end -}}

{{- define "preview.selector" -}}
app.kubernetes.io/name: {{ include "preview.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{- define "preview.postgresSecretName" -}}
{{ include "preview.name" . }}-postgres
{{- end -}}
