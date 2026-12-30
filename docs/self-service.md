# Self-service des equipes (charts/team-template)

## Principe
Une equipe est declaree par un fichier `teams/team-<nom>.yaml` ajoute par Pull Request.
L'ApplicationSet `mlops-teams` lit `teams/team-*.yaml` sur `main`, cree le namespace
`team-<nom>` (labels `mlops-security=enabled`, `team=<nom>`) et applique le chart
`charts/team-template` avec ce fichier comme valeurs. Modele : `docs/team-example.yaml`.

## Ce que le chart cree
- ResourceQuota `team-quota` et LimitRange `team-limits`
- ServiceAccount `team-workload`
- Role `team-member` + RoleBinding vers le groupe `team-<nom>` (aucun acces aux Secrets,
  aux Roles/RoleBindings ni aux quotas)
- PVC `team-data` (annotation `Prune=false,Delete=false`)
- 3 Jobs (hooks Argo CD, rejoues a chaque synchronisation, idempotents,
  `backoffLimit: 3`, delai maximum 300 s, images a tag explicite, limites CPU/memoire) :
  - `team-<nom>-bucket` (namespace `ml-platform`) : cree le bucket `team-<nom>` avec le
    compte restreint `team-provisioner`
  - `team-mlflow-experiment` : cree l'experience `team-<nom>-...` si elle n'existe pas
    (get-or-create, gere la creation concurrente, echec si l'experience est supprimee)
  - `team-data-check` : ecrit et relit un fichier sur le PVC. Necessaire car la
    StorageClass `standard` de kind est `WaitForFirstConsumer` (sans Pod, le PVC resterait
    `Pending` et l'Application `Progressing`).

## Validation du contrat
Schema JSON (`values.schema.json`) + `templates/validate.yaml` : le bucket et le groupe
doivent valoir `team-<nom>`, l'experience doit commencer par `team-<nom>-`.
Verifie : nom `Alpha`, bucket `team-other`, groupe `system:masters` et memoire `beaucoup`
sont refuses par `helm template`.

## Compte restreint team-provisioner
Politique MinIO : `s3:CreateBucket`, `s3:ListBucket`, `s3:GetBucketLocation` sur
`arn:aws:s3:::team-*` uniquement. Verifie depuis un Pod : creation de `team-probe`
acceptee ; creation d'`autre-bucket`, ecriture d'un objet et commandes admin refusees.
Les identifiants sont dans le SealedSecret `minio-credentials` (jamais en clair dans Git).
Le compte administrateur n'est jamais expose aux equipes.

## Tests
- `make test-teams` : services ML + pour chaque equipe (decouvertes via les Applications
  Argo CD labellisees `team`) objets, PVC Bound, Jobs termines, droits RBAC positifs et
  negatifs, droits croises entre equipes. Resultat : 58/58 avec `alpha` et `beta`.
- Droits teste avec `kubectl auth can-i --as=<utilisateur> --as-group=team-<nom>`.

## Evaluation de l'isolation (a separer de Kubernetes)
| Niveau | Resultat |
|---|---|
| Kubernetes (namespace, RBAC, quotas) | Isole : un groupe n'a aucun droit dans le namespace d'une autre equipe ni dans `ml-platform` (verifie) |
| MLflow | NON isole : pas d'authentification ; un Pod de `team-alpha` liste `team-beta-experiment`. L'isolation est logique (prefixe impose par le chart), pas imposee |
| MinIO | Acces anonyme refuse (HTTP 403). Pas de compte S3 par equipe : MinIO ne permet pas de deleguer la creation d'utilisateurs avec des droits limites sans droits administrateur. `team-provisioner` peut creer n'importe quel bucket `team-*` ; la coherence nom de bucket / equipe repose sur `validate.yaml` |
| Reseau | Aucune restriction observee : un Pod d'equipe atteint MLflow et MinIO |

## Limites connues
- Image `mlflow-server:3.1.1-2` construite et chargee localement (`scripts/load-images.ps1`) ;
  le Job d'experience en depend.
- Le bucket vide `team-probe` cree pour le test du provisionneur reste a supprimer avec le
  compte administrateur.
- Pendant cette seance, la CI GitHub Actions est restee en file d'attente ; les validations
  (`helm lint --strict`, `helm template`, `make test-full`, `make test-teams`) ont ete faites
  en local.
