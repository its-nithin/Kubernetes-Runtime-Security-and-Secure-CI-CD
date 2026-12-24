# Kubernetes runtime security and secure CI/CD

A learning project that secures a small workload from commit to runtime. Each control comes with a test that shows it blocking or detecting something bad.

| Step | Control | Proof | Status |
|---|---|---|---|
| 1 | Pipeline scans images, secrets and configuration | Bad inputs are blocked | Done |
| 2 | Cluster policies refuse privileged containers | A privileged pod is rejected | In progress |
| 3 | Falco detects suspicious activity | Simulated attacks raise alerts | Planned |
| 4 | Short AWS demo | Recording and write-up | Planned |

## Pipeline

| Job | Tool | Fails when |
|---|---|---|
| `test` | unittest | The app is broken |
| `secrets` | Gitleaks | Any commit in the history contains a credential |
| `config` | Trivy | The Dockerfile or manifests have a high or critical misconfiguration |
| `image` | Trivy | The image has a high or critical vulnerability with a fix available |
| `cluster` | kind, Kyverno | A cluster control fails to block a bad pod, connection or permission |
| `gates-block-bad-input` | Both | A scanner lets a leaked token, privileged pod or vulnerable image through |

Vulnerabilities with no fix yet are not blocked, because nobody could act on them.

## Run it locally (Linux x86-64 with Docker)

```sh
python3 -m unittest -v
scripts/install-tools.sh
docker build -t demo-api:0.1.0 .
scripts/scan.sh secrets .
scripts/scan.sh config .
scripts/scan.sh image demo-api:0.1.0
scripts/test-gates.sh
```

## Cluster controls

| Control | Where | What it stops |
|---|---|---|
| Kyverno policies | `policies/` | Privileged containers, host access, and images without a fixed version, in every namespace except system ones |
| Pod Security Standard | `deploy/app.yaml` | Anything outside the `restricted` profile in the `demo` namespace, such as running as root |
| Network policies | `deploy/network.yaml` | All traffic to and from the app, except from labelled clients |
| Access role | `deploy/rbac.yaml` | The deployer reading secrets, opening a shell in a pod, or working outside `demo` |

Build the cluster, prove the controls, then remove it (needs Docker and about 4 GB of free RAM):

```sh
scripts/cluster-up.sh
scripts/test-cluster.sh
.tools/kind delete cluster --name runtime-security
```

Known limit: the deployer cannot read secrets directly, but it can deploy a pod that mounts one from the same namespace. Kubernetes roles cannot prevent that, so do not keep unrelated secrets in `demo`.

## Why the tools are pinned

In March 2026 attackers replaced Trivy release tags with malicious code ([GHSA-69fq-xp46-6x23](https://github.com/aquasecurity/trivy/security/advisories/GHSA-69fq-xp46-6x23)). This project installs each scanner by version and SHA-256, and pins GitHub Actions to a full commit.
