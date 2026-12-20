# Step 5 — New HTTPS architecture: cert-manager + Let's Encrypt HTTP-01

[Overview](PHASE-08-IMPLEMENTATION.md) · [Previous: bootstrap](04-BOOTSTRAP-AND-GITOPS.md) · [Next: login/CI](06-LOGIN-AND-CI.md) · [Old Phase 7 DNS-01](../https-tls/README.md)

## Exactly how Phase 8 differs from Phase 7

| Detail | Phase 7 manual HTTPS | Phase 8 Terraform rebuild |
| --- | --- | --- |
| ACME challenge | Manual **DNS-01** TXT records in GoDaddy | **HTTP-01** served by cert-manager using `vpro-ingress` |
| Certificate scope | Wildcard `*.vishnuhosting.xyz` + apex | Single host `vprofile.vishnuhosting.xyz` |
| Issuance tool | Certbot on administration EC2 | cert-manager Helm release in EKS |
| Final Secret | Manually generated and applied `vprofile-tls` | cert-manager automatically generates/renews `vprofile-tls` |
| Renewal | Not automatic without DNS automation | cert-manager manages renewals while it runs and public HTTP-01 reachability persists |
| Required DNS | TXT records for DNS-01 | Existing `vprofile` CNAME must resolve to NLB; public port 80 reachable |

**You must NOT follow the old Phase 7 manual certificate steps when rebuilding this new setup.** Use the HTTP-01 procedure below. This hostname-only certificate does not cover wildcard subdomains.

## 1. Confirm NLB and GoDaddy DNS

For the observed run, the GoDaddy CNAME `vprofile` pointed to:

```text
k8s-nginxing-nginxing-6f5674268e-4b4a76bacc6c005d.elb.ap-southeast-2.amazonaws.com
```

This name changes whenever the NLB is destroyed and recreated. Obtain the **new** hostname before updating GoDaddy:

```bash
kubectl get svc nginx-ingress-controller -n nginx-ingress
kubectl get ingress vpro-ingress -n default
dig @8.8.8.8 vprofile.vishnuhosting.xyz CNAME +short
dig @8.8.8.8 vprofile.vishnuhosting.xyz A +short
```

The AWS NLB forwards TCP 80/443 to F5 NGINX; NGINX performs TLS termination using the Kubernetes Secret. An NLB TCP:443 listener alone does **not** mean a valid certificate is configured.

## 2. Install cert-manager as a Terraform Helm release

Add [`terraform/02-platform/cert-manager.tf`](../../terraform/02-platform/cert-manager.tf) if absent. The **recorded working configuration** was:

```hcl
resource "helm_release" "cert_manager" {
  name             = "cert-manager"
  namespace        = "cert-manager"
  create_namespace = true
  repository       = "oci://quay.io/jetstack/charts"
  chart            = "cert-manager"
  version          = "v1.22.0"

  values = [yamlencode({ crds = { enabled = true } })]
  wait    = true
  timeout = 600
}
```

In the recorded run, this was added *after* the first three platform Helm releases were installed, and Terraform subsequently planned **one** new resource. For a brand-new cluster with the file present from the start, all platform releases may be planned together.

```bash
terraform -chdir=terraform/02-platform fmt
terraform -chdir=terraform/02-platform validate
terraform -chdir=terraform/02-platform plan   -var-file=environments/prod.tfvars -out=prod-cert-manager.tfplan
terraform -chdir=terraform/02-platform apply prod-cert-manager.tfplan
kubectl get pods -n cert-manager
helm list -A
```

Observed: three cert-manager pods (`controller`, `cainjector`, `webhook`) were Ready.

## 3. Define ClusterIssuer

Use [`bootstrap/letsencrypt-clusterissuer.yaml`](../../bootstrap/letsencrypt-clusterissuer.yaml). A **working reference** matching your corrected setup:

```yaml
apiVersion: cert-manager.io/v1
kind: ClusterIssuer
metadata:
  name: letsencrypt-prod
spec:
  acme:
    email: REPLACE_WITH_EMAIL_YOU_CONTROL@example.com
    server: https://acme-v02.api.letsencrypt.org/directory
    privateKeySecretRef:
      name: letsencrypt-prod-account-key
    solvers:
      - http01:
          ingress:
            name: vpro-ingress
```

`name: vpro-ingress` is essential in this setup: it tells cert-manager to *edit the existing Ingress temporarily* for the HTTP-01 challenge, rather than creating a competing hostname route. Unlike `ingressClassName: nginx`, `name` does not choose a new Ingress class; it targets a preexisting Ingress. Because `ClusterIssuer` is cluster-scoped and `name` references the application Ingress, this example is specific to this single demo application, not a universal multi-tenant issuer configuration.

```bash
kubectl apply -f bootstrap/letsencrypt-clusterissuer.yaml
kubectl get clusterissuer letsencrypt-prod
kubectl get clusterissuer letsencrypt-prod -o   jsonpath='{.spec.acme.solvers[0].http01.ingress.name}{"\n"}'
```

Observed: `READY=True`, `vpro-ingress` solver target.

## 4. Adjust the Argo CD-managed F5 NGINX Ingress template

Modify [`helm/vprofile-chart/templates/appingress.yaml`](../../helm/vprofile-chart/templates/appingress.yaml) to contain **both** annotations (retain existing templated host and TLS fields):

```yaml
metadata:
  name: vpro-ingress
  annotations:
    nginx.org/ssl-redirect: "true"
    acme.cert-manager.io/http01-edit-in-place: "true"
```

The F5 controller recognizes active `cm-acme-http-solver-` paths and exempts them from HTTPS redirect while the challenge runs. This is the **F5** annotation `nginx.org/*`, not the community `nginx.ingress.kubernetes.io/*` annotation family.

```bash
helm lint helm/vprofile-chart
git add helm/vprofile-chart/templates/appingress.yaml
git commit -m 'Allow cert-manager HTTP-01 challenge in existing F5 Ingress'
git push origin main
kubectl get application vprofile -n argocd
kubectl get ingress vpro-ingress -n default -o   jsonpath='{.metadata.annotations.acme\.cert-manager\.io/http01-edit-in-place}{"\n"}'
```

The actual rollout confirmed this annotation was present. `helm lint` **does not push it to EKS**; Git/Argo CD synchronization does. The prior failed HTTP-01 attempt had the error `tls: unrecognized name` because the challenge was redirected to HTTPS before a certificate was issued.

## 5. Define the Certificate

Use [`bootstrap/vprofile-certificate.yaml`](../../bootstrap/vprofile-certificate.yaml):

```yaml
apiVersion: cert-manager.io/v1
kind: Certificate
metadata:
  name: vprofile-tls
  namespace: default
spec:
  secretName: vprofile-tls
  dnsNames:
    - vprofile.vishnuhosting.xyz
  issuerRef:
    name: letsencrypt-prod
    kind: ClusterIssuer
```

Apply and verify:

```bash
kubectl apply -f bootstrap/vprofile-certificate.yaml
kubectl get certificate -n default
kubectl get orders,challenges -n default
kubectl get secret vprofile-tls -n default
```

The first, unsuccessful attempt used `ingressClassName: nginx`, causing a self-check redirect to HTTPS with `tls: unrecognized name`. After correcting the solver to `name: vpro-ingress` and applying the Ingress annotation, **the request succeeded**: Order `valid`, Certificate `Ready=True`, TLS Secret type `kubernetes.io/tls` created. Do **not** routinely delete issued Certificates or retry ACME repeatedly; respect rate limits. Deleting/recreating the unissued Certificate was an isolated demo recovery step, not a normal renewal procedure.

If an Order is still pending, inspect `kubectl describe challenge ...` and verify challenge path routing, not just a generic `curl /` response.

## 6. Verify live TLS and HTTP redirect

```bash
curl -Iv https://vprofile.vishnuhosting.xyz
curl -I http://vprofile.vishnuhosting.xyz
kubectl get certificate vprofile-tls -n default
kubectl get secret vprofile-tls -n default
```

Observed:

```text
Certificate: CN=vprofile.vishnuhosting.xyz
Issuer: Let's Encrypt YR2
Valid at observation: 20 Dec 2026 -> 20 Mar 2027
TLSv1.3: handshake verified via OpenSSL
HTTP/1.1 200 from F5 NGINX / Tomcat
HTTP port 80: 301 redirect to HTTPS
```

**Never use `curl -k` as proof of correct TLS.** cert-manager automatically renews certificates while its controller, ACME access, correct DNS, Ingress routes and cluster remain available. If the demo is torn down, automatic renewal ends and the DNS CNAME should be removed/updated.

Official docs: [cert-manager HTTP01](https://cert-manager.io/docs/configuration/acme/http01/), [cert-manager Ingress annotations](https://cert-manager.io/docs/usage/ingress/), [F5 ingress annotations](https://docs.f5.com/nginx-ingress-controller/configuration/ingress-resources/advanced-configuration-with-annotations/).
