# Kubernetes runtime security and secure CI/CD

A learning project that secures a small workload from commit to runtime. Each control comes with a test that shows it blocking or detecting something bad.

| Step | Control | Proof | Status |
|---|---|---|---|
| 1 | Pipeline scans images, secrets and configuration | Bad inputs are blocked | In progress |
| 2 | Cluster policies refuse privileged containers | A privileged pod is rejected | Planned |
| 3 | Falco detects suspicious activity | Simulated attacks raise alerts | Planned |
| 4 | Short AWS demo | Recording and write-up | Planned |

## Pipeline

| Job | Tool | Fails when |
|---|---|---|
| `test` | unittest | The app is broken |
| `secrets` | Gitleaks | Any commit in the history contains a credential |
| `config` | Trivy | The Dockerfile or manifests have a high or critical misconfiguration |
| `image` | Trivy | The image has a high or critical vulnerability with a fix available |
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

## Why the tools are pinned

In March 2026 attackers replaced Trivy release tags with malicious code ([GHSA-69fq-xp46-6x23](https://github.com/aquasecurity/trivy/security/advisories/GHSA-69fq-xp46-6x23)). This project installs each scanner by version and SHA-256, and pins GitHub Actions to a full commit.
