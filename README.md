# Kubernetes runtime security and secure CI/CD

A learning project that secures a small workload from commit to runtime. Each control comes with a test that shows it blocking or detecting something bad.

| Stage | Control | Proof |
|---|---|---|
| Before deployment | Pipeline scans images, secrets and configuration | Three bad inputs are blocked |
| At deployment | Kyverno, Pod Security, network policies and a narrow deployer role | 17 cluster checks |
| While running | Falco watches system calls | Four simulated attacks raise alerts, and normal use raises none |

See the [test evidence](docs/evidence.md) and the [design walkthrough](docs/walkthrough.md), which also lists what the project does not do.

## Pipeline

| Job | Tool | Fails when |
|---|---|---|
| `test` | unittest | The app is broken |
| `secrets` | Gitleaks | Any commit in the history contains a credential |
| `config` | Trivy | The Dockerfile or manifests have a high or critical misconfiguration |
| `image` | Trivy | The image has a high or critical vulnerability with a fix available |
| `cluster` | kind, Kyverno, Falco | A cluster control lets something bad through, or a simulated attack raises no alert |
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

Build the cluster, prove the controls and the detection, then remove it. This needs Docker and a Linux kernel of 5.8 or newer:

```sh
scripts/cluster-up.sh
scripts/test-cluster.sh
scripts/falco-up.sh
scripts/test-detection.sh
.tools/kind delete cluster --name runtime-security
```

Known limit: the deployer cannot read secrets directly, but it can deploy a pod that mounts one from the same namespace. Kubernetes roles cannot prevent that, so do not keep unrelated secrets in `demo`.

## Runtime detection

Falco runs on every node with four Linux capabilities instead of privileged mode. `falco/custom_rules.yaml` adds two rules to its built-in set: any unexpected process in the app container, and any read of a pod's Kubernetes credentials. To see alerts:

```sh
.tools/kubectl --context kind-runtime-security -n falco logs -l app=falco --tail=50 | grep '^{'
```

## Why the tools are pinned

In March 2026 attackers replaced Trivy release tags with malicious code ([GHSA-69fq-xp46-6x23](https://github.com/aquasecurity/trivy/security/advisories/GHSA-69fq-xp46-6x23)). This project installs each scanner by version and SHA-256, and pins GitHub Actions to a full commit.
