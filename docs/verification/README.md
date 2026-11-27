# Recorded local verification

These files record checks completed on **27 November 2026**. They are evidence from the project session, not continuously refreshed CI results.

| File | What it records |
| --- | --- |
| `api-crud-result.txt` | Frontend HTML/assets, health and API CRUD through Nginx; pre-existing tasks unchanged |
| `browser-result.json` | Real Chrome interface create/read/update/reload/delete and no uncaught page errors |
| `api-retry-result.json` | Initial database unavailability, readiness recovery and zero process restarts |
| `api-auth-retry-result.json` | The same startup recovery using authenticated temporary MongoDB |
| `cluster-health-result.json` | Ten authenticated Kubernetes API-server health samples after restart |
| `storage-result.json` | Dynamic provisioning and read/write using a separate retained test claim |
| `mongo-validation.json` | Original collection validation: one valid record, no errors |

Screenshots are in `../images/`. The browser test's temporary task was deleted afterward. Original task data, the original MongoDB PVC and Docker volumes were preserved. The separate 16 MiB storage test PVC was retained under the no-PVC-deletion instruction.

To repeat the checks against the retained local setup, follow `../../k8s_local/README.md`. AWS operation is not represented by these local results.
