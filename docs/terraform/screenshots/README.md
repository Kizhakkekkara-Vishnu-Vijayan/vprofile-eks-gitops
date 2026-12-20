# Phase 8 screenshots

This folder contains the screenshots referenced by the Terraform Phase 8 documentation.

## Annotated screenshots with red boxes

These images highlight the most important proof points in the end-to-end GitOps flow:

1. [SSH tunnel / EC2 public IP](phase8-ssh-tunnel-annotated.png)
2. [Argo CD `Synced` state and commit `cc2ec08`](phase8-argocd-sync-annotated.png)
3. [Docker Hub tag and digest evidence](phase8-dockerhub-tag-annotated.png)
4. [GitHub `values.yaml` history for commit `cc2ec08`](phase8-github-values-history-annotated.png)

## Original screenshots

- [Argo CD port-forward terminal](phase8-argocd-port-forward.png)
- [SSH tunnel configuration](phase8-ssh-tunnel-original.png)
- [Argo CD login page](phase8-argocd-login.png)
- [Argo CD application tree](phase8-argocd-sync-original.png)
- [Docker Hub tags page](phase8-dockerhub-original.png)
- [GitHub bot commit diff page](phase8-github-values-history-original.png)
- [VProfile login page](phase8-vprofile-login.webp)
- [VProfile welcome page](phase8-vprofile-welcome.webp)
- [AWS NLB details](phase8-nlb.webp)
- [S3 remote state objects](phase8-remote-state-s3.webp)

## How to read the commit/image flow

- **Source code commit** builds a new Docker image in GitHub Actions.
- The Docker image is tagged as `sha-<source_commit_sha>`.
- The workflow then creates a **bot commit** that updates `helm/vprofile-chart/values.yaml`.
- In this lab run, the **bot commit** visible in Argo CD is **`cc2ec08`**.
- That bot commit updates the image tag to **`sha-0c6f1a151f1179e82c6a68636f05a15ace4a0e0d`**.
- Docker Hub shows the image tag and digest for the built image.
- Argo CD shows the **Git revision** it synced, which is the bot commit, not the original source commit.

So the practical chain is:

```text
source commit 0c6f1a1...
  -> GitHub Actions builds Docker image sha-0c6f1a1...
  -> bot commit cc2ec08 updates values.yaml
  -> Argo CD syncs commit cc2ec08
  -> Kubernetes deploys image docvishnu1/vprofileapp:sha-0c6f1a1...
```
