# Design walkthrough

The project follows one small app from commit to runtime. Each stage assumes the one before it can fail.

```
commit -> pipeline scans -> cluster admission -> network and access limits -> Falco
          (step 1)          (step 2)             (step 2)                    (step 3)
```

## 1. Before deployment: the pipeline

**Threat:** a mistake or a malicious change ships with a leaked secret, a vulnerable image or an unsafe setting.

- `scripts/scan.sh` runs the scans. It exits with 10 for findings, so a crashed scanner (any other code) is never confused with a real finding.
- `scripts/test-gates.sh` feeds each scan something bad and expects exactly 10. Without it, a scanner that silently stopped working would look like a clean result.
- Scanners are pinned by checksum, and GitHub Actions by commit. A release tag can be moved to malicious code, as happened to Trivy in March 2026. A checksum cannot.
- The image is built from a base pinned by digest, takes current security updates, has no `pip`, and runs as user 10001.

## 2. At deployment: the cluster says no

**Threat:** someone skips the pipeline and deploys straight to the cluster.

- **Kyverno** checks every new or changed pod. A privileged container has nearly full control of the host, so it is refused, including init containers and debug containers added later.
- **Pod Security Standards** are built into Kubernetes and enforce the stricter `restricted` profile on `demo`. They overlap with Kyverno on purpose: Kyverno covers all other non-system namespaces.
- **System namespaces are exempt**, because their components need host access. Anyone who can create pods in those namespaces bypasses the policies, so access to them must stay limited.
- **Network policies** start from "deny everything". The app cannot open any outgoing connection, so a compromised app has no direct way to send data out.
- **The deployer role** can update the app and little else. The first draft could also change services. The step 1 scan rejected it, because changing a service can redirect traffic to an attacker's pod.

## 3. While running: Falco

**Threat:** an attacker gets into a running container through a flaw nobody knew about.

- **Falco** watches system calls using eBPF, which runs small checked programs inside the Linux kernel. Containers share the host's kernel, so one Falco per node sees them all.
- **Falco's own access is limited** to four capabilities instead of privileged mode. It is a powerful component, so it is also a target.

| Simulated attack | Rule | Why it matters |
|---|---|---|
| Shell opened in the app container | Unexpected process in demo-api (custom) | The app only ever runs one process, so anything else is suspicious |
| `/etc/shadow` read | Read sensitive file untrusted (built in) | Collecting password hashes |
| Service account token read | Service account token read (custom) | Stolen credentials for the Kubernetes API |
| New program copied in and run | Drop and execute new binary in container (built in) | Common first step after a break-in |

## What this project does not do

- Falco **detects but does not block**, and alerts go only to its log. A real setup would send them to a chat or paging tool.
- Images are **not signed**, so the cluster does not verify that an image came from this pipeline.
- The scanned image is **not the exact one** used in the cluster tests. Each job builds its own from the same Dockerfile, and package updates can differ between builds. A real setup would build once, then scan, sign and deploy that same image.
- The pipeline **tests** the cluster controls but does not deploy to a long-lived cluster.
- Nothing here has run on a cloud provider. Tests use a local kind cluster on GitHub's machines.
- The attacks are simple simulations of single techniques. They do not measure how Falco copes with an attacker who tries to hide.
