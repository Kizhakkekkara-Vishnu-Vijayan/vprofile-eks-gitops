# Step 8 — Safe teardown of the Terraform-managed demo

[Overview](PHASE-08-IMPLEMENTATION.md) · [Previous: verified evidence](07-VERIFIED-EVIDENCE.md) · [Git checklist](11-GIT-CHECKLIST.md)

> **DANGEROUS: destructive commands.** This section is a **reviewed teardown procedure**, not evidence that the new Terraform environment has already been destroyed. The run was still live in the supplied 20 Dec 2026 evidence. `terraform destroy` is not a substitute for deleting the Kubernetes-created NLB and EBS claim first. The separate administration EC2, DNS and S3 backend bucket are **not** owned by these Terraform roots.

## 0. Prepare and verify identity

Save any screenshots, code and required database backup **outside the EC2**. Verify code and `.terraform.lock.hcl` are pushed to Git and no state files are. From the repository root:

```bash
cd /home/ubuntu/vprofile-eks-gitops
aws sts get-caller-identity
terraform -chdir=terraform/01-infrastructure workspace show
terraform -chdir=terraform/02-platform workspace show
kubectl config current-context
kubectl get application vprofile -n argocd
```

**STOP if either workspace is not `prod` or the kubectl context is not the intended demo cluster.** If you plan to reuse the domain, update/remove the GoDaddy `vprofile` CNAME before/after deleting the NLB.

## 1. Record AWS-managed volume and NLB IDs before deletion

```bash
PV=$(kubectl get pvc db-pv-claim -n default -o jsonpath='{.spec.volumeName}')
EBS_VOL=$(kubectl get pv "$PV" -o jsonpath='{.spec.csi.volumeHandle}')
echo "PV=$PV, EBS_VOL=$EBS_VOL"

NLB_DNS=$(kubectl get svc nginx-ingress-controller -n nginx-ingress   -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
echo "NLB=$NLB_DNS"

aws ec2 describe-volumes --volume-ids "$EBS_VOL" --region ap-southeast-2   --query 'Volumes[].[VolumeId,State,Size,Attachments[0].InstanceId]' --output table
```

## 2. Delete the Argo CD Application and owned workloads

The Application may have automated sync; deleting individual Deployments while Argo CD remains active could recreate them. Delete the **Application** with a cascading cleanup and verify all VProfile Pods have terminated:

```bash
kubectl patch application vprofile -n argocd --type merge   -p '{"metadata":{"finalizers":["resources-finalizer.argocd.argoproj.io"]}}'
kubectl delete application vprofile -n argocd --wait=true --timeout=300s
kubectl get deployments,pods,ingress,svc -n default
```

If VProfile resources remain after Argo CD finishes, inspect and delete **only the known lab resource names** after confirming ownership. Do **not** delete the entire default namespace.

## 3. Remove cert-manager-owned Certificate and application bootstrap objects

```bash
kubectl delete certificate vprofile-tls -n default --ignore-not-found
kubectl delete clusterissuer letsencrypt-prod --ignore-not-found
kubectl delete pvc db-pv-claim -n default --ignore-not-found
kubectl delete secret app-secret -n default --ignore-not-found
```

The gp3 StorageClass `reclaimPolicy: Delete` should trigger removal of the underlying EBS volume when the PVC is deleted and MySQL is gone. Keep EBS CSI add-on and EKS running until AWS confirms deletion:

```bash
aws ec2 wait volume-deleted --volume-ids "$EBS_VOL" --region ap-southeast-2
# Expected afterward: InvalidVolume.NotFound
aws ec2 describe-volumes --volume-ids "$EBS_VOL" --region ap-southeast-2
```

If the waiter fails, inspect the PV, CSI driver, EBS attachment and finalizers; **do not** destroy the EKS cluster before resolving it. Remove lab-created `gp3` StorageClass only after all dependent PVCs are gone:

```bash
kubectl delete storageclass gp3 --ignore-not-found
```

## 4. Delete NGINX LoadBalancer Service while AWS LBC is running

```bash
kubectl delete svc nginx-ingress-controller -n nginx-ingress --wait=true --timeout=300s
```

The AWS Load Balancer Controller is still installed and can clean up the NLB and target groups. Identify the NLB name from the saved DNS or `aws elbv2 describe-load-balancers` (do not blindly delete all account load balancers). Verify the **specific** demo NLB is absent before Terraform platform destruction:

```bash
aws elbv2 describe-load-balancers --region ap-southeast-2   --query 'LoadBalancers[].[LoadBalancerName,State.Code,VpcId]' --output table
```

If it persists, inspect `kubectl logs -n kube-system deployment/aws-load-balancer-controller --tail=100` and finalizer errors, rather than deleting the controller first.

## 5. Destroy Stage 02, then Stage 01 — NOT the other way around

From repository root, with both workspaces still `prod` and tfvars matching:

```bash
terraform -chdir=terraform/02-platform plan -destroy   -var-file=environments/prod.tfvars -out=prod-platform-destroy.tfplan
terraform -chdir=terraform/02-platform show -no-color prod-platform-destroy.tfplan | less
terraform -chdir=terraform/02-platform apply prod-platform-destroy.tfplan
```

After Stage 02 Helm releases are removed, destroy Stage 01:

```bash
terraform -chdir=terraform/01-infrastructure plan -destroy   -var-file=environments/prod.tfvars -out=prod-infra-destroy.tfplan
terraform -chdir=terraform/01-infrastructure show -no-color prod-infra-destroy.tfplan | less
terraform -chdir=terraform/01-infrastructure apply prod-infra-destroy.tfplan
```

Or `terraform destroy -var-file=...` from the appropriate root after review, **not from the Git repository root**. Explicit saved destroy plans support safer review. Don't reuse outdated saved plans. If deletion reports dependencies, resolve them and re-run `plan -destroy` rather than deleting shared AWS resources manually.

## 6. Verify AWS side and clean external resources

```bash
aws eks describe-cluster --name vprofile-prod-eks --region ap-southeast-2
aws elbv2 describe-load-balancers --region ap-southeast-2 --output table
aws ec2 describe-volumes --region ap-southeast-2   --query 'Volumes[].[VolumeId,State,Size]' --output table
aws cloudformation list-stacks --region ap-southeast-2 --output table
```

Expected for EKS: `ResourceNotFoundException`; for the specific NLB/volume: absent. Check orphaned target groups, detached EBS volumes, snapshots, public IPv4/EIPs, security groups and VPCs. Deleting Terraform infrastructure does **not** terminate the separately created administration EC2; terminate it through EC2/CloudShell **last** after copying data and verifying. The GoDaddy record must no longer point to the deleted NLB. The S3 Terraform backend bucket and historical state versions are intentionally retained until you explicitly choose to archive/delete them, and may incur S3 storage charges.

## 7. Workspace-specific precautions

To destroy `dev` or `uat` later, switch **both** roots to the desired workspace using the selector, supply matching tfvars and update DNS/Ingress hostname/credentials accordingly. `terraform.workspace` alone does not automatically change shared Helm `values.yaml`, GoDaddy records or the namespace. The current bootstrap Certificate and host are **specific to this one demo**; don't point two workspaces at the same public domain without planned cutover.
