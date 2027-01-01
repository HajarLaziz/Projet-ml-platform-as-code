# workloads/

Manifestes Kubernetes proposes par les equipes par pull request (pods, Deployments...).
La CI (job "Kyverno Workload Check") les controle avec les 4 politiques de `platform/policies/`:
pas de conteneur privilegie, pas de tag `latest`, limits CPU/memoire obligatoires, label `team` obligatoire.
Chaque ressource doit declarer `metadata.namespace`. Une violation fait echouer la CI.