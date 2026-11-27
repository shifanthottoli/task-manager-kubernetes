# Legacy AWS workload reference

These files come from the original project and are retained as historical reference. Use `../k8s_local/` for the tested local workflow and `../aws_next/` for the separate, unapplied AWS proposal.

The original frontend Service targets a different port from the local static Nginx image. Do not combine the local images with this old Service configuration.

The inherited `mongo/secrets.yaml` contained a hardcoded demonstration password. It is omitted from this public snapshot and ignored by Git. `mongo/secrets.example.yaml` contains placeholders only; it is not used by the local workflow. Kubernetes Secret encoding is not encryption.
