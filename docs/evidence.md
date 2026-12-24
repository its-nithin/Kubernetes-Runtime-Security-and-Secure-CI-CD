# Test evidence

Output copied from [this pipeline run](https://github.com/its-nithin/Kubernetes-Runtime-Security-and-Secure-CI-CD/actions/runs/51479475040/job/159088224303) on 24 December 2026, for commit `f3e2270`. The pipeline repeats these tests on every pull request. Long alert lines are shortened.

## Bad inputs blocked by the pipeline

```
PASS  blocked: leaked token
PASS  blocked: privileged container
PASS  blocked: vulnerable image
```

## A failed check blocks the merge

All six checks are required on `main`. To test that, [pull request 4](https://github.com/its-nithin/Kubernetes-Runtime-Security-and-Secure-CI-CD/pull/4) added a privileged pod on 24 December 2026. The `config` check failed with one high finding, the other five passed, and GitHub disabled the merge button with "Required checks failing". The pull request was closed without merging.

## Cluster controls

```
-- Admission: Kyverno, in a namespace with no other protection
PASS  refused: privileged container
PASS  refused: host process access
PASS  refused: host folder mount
PASS  refused: image tagged latest
PASS  refused: privileged deployment
-- Admission: Pod Security Standard in the demo namespace
PASS  refused: container that may run as root
-- A normal pod is still allowed
PASS  allowed: ordinary pods start
PASS  refused: privileged debug container added to a running pod
-- Network isolation
PASS  allowed: labelled client reaches the app
PASS  blocked: unlabelled pod cannot reach the app
PASS  allowed: ordinary pod reaches the Kubernetes API address
PASS  blocked: the app cannot reach the Kubernetes API address
-- Deployer permissions
PASS  yes: update the app
PASS  no: read secrets
PASS  no: open a shell in a pod
PASS  no: deploy to another namespace
PASS  no: change security policies
```

## Runtime detection

```
-- Normal use
PASS  quiet: 20 normal requests to the app raise no alert
-- Simulated attacks
PASS  detected: shell opened in the app container
       Warning: 2026-12-24T01:10:02.765395544+0000: Warning Unexpected process in demo-api | process=sh command=sh -c id; echo mark-2409319865-shell parent=<NA> user_uid=10001 pod=demo-api-89754984c-j
PASS  detected: password file read
       Warning: 2026-12-24T01:10:02.978579239+0000: Warning Sensitive file opened for reading by non-trusted program | file=/etc/shadow gparent=<NA> ggparent=<NA> gggparent=<NA> evt_type=open user=roo
PASS  detected: Kubernetes credentials read
       Warning: 2026-12-24T01:10:03.133121390+0000: Warning Service account token read | file=/var/run/secrets/kubernetes.io/serviceaccount/token process=cat command=cat /var/run/secrets/kubernetes.io
PASS  detected: new program dropped and run
       Critical: 2026-12-24T01:10:03.288599156+0000: Critical Executing binary not part of base image | proc_exe=/tmp/busybox proc_sname= gparent=<NA> proc_exe_ino_ctime=1798074603287593812 proc_exe_i
```

## Real problems the pipeline caught while building this

- **Vulnerable base image.** The first image had four high-severity findings from two CVEs in Alpine packages. The build now installs current security updates.
- **Deployer role too broad.** The first draft could change services, which can redirect traffic. The configuration scan rejected it, and the role now only reads them.
- **Unreliable cluster setup.** Kyverno reported ready before the cluster could reach it, so one run failed. The setup now retries.
