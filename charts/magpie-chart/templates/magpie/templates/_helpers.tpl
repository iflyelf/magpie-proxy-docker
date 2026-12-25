{{/* vim: set filetype=mustache: */}}

{{/*
Chart 名称
*/}}
{{- define "magpie.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
完整资源名称
*/}}
{{- define "magpie.fullname" -}}
{{- if .Values.fullnameOverride -}}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- $name := default .Chart.Name .Values.nameOverride -}}
{{- if contains $name .Release.Name -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
镜像地址
*/}}
{{- define "magpie.image" -}}
{{- printf "%s/%s:%s" .Values.image.registry .Values.image.repository (.Values.image.tag | toString) -}}
{{- end -}}

{{/*
硬性节点亲和性 + 硬性 Pod 反亲和性
*/}}
{{- define "magpie.affinity" -}}
{{- $component := index . 0 -}}
{{- $root := index . 1 -}}
affinity:
  nodeAffinity:
    requiredDuringSchedulingIgnoredDuringExecution:
      nodeSelectorTerms:
        - matchExpressions:
            - key: kubernetes.io/os
              operator: In
              values:
                - linux
{{- if $root.Values.nodeLabelKey }}
            - key: {{ $root.Values.nodeLabelKey | quote }}
              operator: In
              values:
                - {{ $root.Values.nodeLabelValue | quote }}
{{- end }}
  podAntiAffinity:
    requiredDuringSchedulingIgnoredDuringExecution:
      - labelSelector:
          matchExpressions:
            - key: app.kubernetes.io/name
              operator: In
              values:
                - {{ include "magpie.name" $root | quote }}
            - key: app.kubernetes.io/component
              operator: In
              values:
                - {{ $component | quote }}
        topologyKey: kubernetes.io/hostname
{{- end -}}

{{/*
镜像拉取密钥
*/}}
{{- define "magpie.imagePullSecrets" -}}
{{- if .Values.image.pullSecrets }}
imagePullSecrets:
{{- toYaml .Values.image.pullSecrets | nindent 2 }}
{{- end }}
{{- end -}}

{{/*
CephFS PVC 名称
*/}}
{{- define "magpie.cephfs.pvcName" -}}
{{- printf "%s-cephfs" (include "magpie.fullname" .) -}}
{{- end -}}

{{/*
CephFS PV 名称
*/}}
{{- define "magpie.cephfs.pvName" -}}
{{- printf "pv-%s-cephfs" (include "magpie.fullname" .) -}}
{{- end -}}
