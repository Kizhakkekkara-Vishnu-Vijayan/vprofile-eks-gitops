# Step 6 — Fix VProfile login: MySQL, JDBC and GitHub Actions

[Overview](PHASE-08-IMPLEMENTATION.md) · [Previous: HTTPS](05-HTTPS-CERT-MANAGER.md) · [Next: evidence](07-VERIFIED-EVIDENCE.md)

## The observed symptom

HTTPS and GET `/` worked (`200`), but browser POST `/login` returned **HTTP 500 / User Not Found**. The MySQL PVC was `Bound`, the MySQL pod `Running`, yet entering an assumed root password interactively returned `ERROR 1045 (28000)`. This did **not** mean the seeded user was absent.

## 1. Investigate safely; don't reinitialize the database

Instead of displaying a password, connect with the MySQL pod's `MYSQL_ROOT_PASSWORD` already injected from Kubernetes Secret:

```bash
kubectl exec -it deployment/vprodb -n default -c vprodb --   sh -c 'export MYSQL_PWD="$MYSQL_ROOT_PASSWORD"; exec mysql -u root accounts'
```

Queries performed in the original run:

```sql
SELECT DATABASE();
SHOW TABLES;
SELECT id, username FROM `user` WHERE username = 'admin_vp';
SELECT COUNT(*) AS total_users FROM `user`;
```

Observed: database `accounts`; tables `role`, `user`, `user_role`; account `admin_vp` ID 7; 10 seeded users.

MySQL TCP authenticated using its configured password:

```bash
kubectl exec deployment/vprodb -n default -c vprodb -- sh -c   'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql --protocol=TCP -h vprodb -P 3306    -u root accounts -e "SELECT CURRENT_USER(), DATABASE();"'
```

Observed: `root@%`, `accounts`. **A local socket success is not the same as a Java JDBC connection**; TCP confirms MySQL accepts the configuration through Kubernetes networking.

## 2. Verify the Java WAR JDBC config without revealing its password

```bash
kubectl exec deployment/vproapp -n default -c vproapp -- sh -c '
  p=/usr/local/tomcat/webapps/ROOT/WEB-INF/classes/application.properties
  grep -E "^(jdbc.url|jdbc.username)=" "$p"
  grep -q "^jdbc.password=" "$p" && echo "JDBC password key present (hidden)"
'
```

The observed host was `vprodb:3306/accounts` with `root` username. A comparison of the JDBC password in the WAR with `app-secret/db-pass` produced **MISMATCH**. The test hid values but the logic did temporarily store passwords in environment variables of the admin shell; use secure secret handling and unset variables. This explains the strong suspicion of failed JDBC authentication, though no application stack trace was captured.

## 3. Source and Helm fixes

The Git changes made during the run:

```properties
# src/main/resources/application.properties
jdbc.password=${DB_PASSWORD}
```

And inside the **vproapp container** (not its init container), in [`appdeploy.yaml`](../../helm/vprofile-chart/templates/appdeploy.yaml):

```yaml
env:
  - name: DB_PASSWORD
    valueFrom:
      secretKeyRef:
        name: app-secret
        key: db-pass
```

Validate syntax and rendering **before** commit:

```bash
helm lint helm/vprofile-chart
helm template vprofile helm/vprofile-chart --show-only templates/appdeploy.yaml   | grep -A 7 'name: DB_PASSWORD'
```

An initial edit caused YAML indentation error (`did not find expected '-' indicator`). Fixing indentation made Helm lint pass. The recorded source changes were committed with message `fix: externalize VProfile database credentials` (short commit `0c6f1a1`) and pushed to `main`. GitHub Actions rebuilt the image; Argo CD rolled out `vproapp` successfully, and login then displayed the welcome screen.

### Important follow-up: packaged WAR still had a literal property

After the successful rollout the running Pod showed `DB_PASSWORD is configured`, **but** the runtime file still printed `jdbc.password=<literal>` instead of `${DB_PASSWORD}`. The current run's UI **works**, but the test **does not prove that Java dynamically uses the Secret**. This may be due to Maven resource filtering, startup-time substitution, or the application reading a different property source. Inspect the source POM, build steps and runtime configuration before claiming the password is absent from image layers. **Do not print literal passwords in new logs or public documentation.** Previously built images and Git history may retain credentials.

## 4. GitHub Actions / GitOps route

Workflow: [`.github/workflows/ci.yaml`](../../.github/workflows/ci.yaml). Four jobs:

1. `build`: Java 21 Maven WAR.
2. `test`: Maven tests.
3. `docker`: Docker Buildx push application image to Docker Hub with `sha-${github.sha}` and `latest`, database bootstrap image.
4. `update-helm`: bot commits new Docker tag to Helm `values.yaml`, allowing Argo CD to reconcile.

`helm/**`, `docs/**`, `bootstrap/**`, `argocd/**` were already ignored by the CI build path filters in the earlier repository snapshot; **also add** `terraform/**` and `scripts/**` as ignored paths for infra-only changes if not already configured. Preserve your working workflow; do not blindly overwrite it.

Verify:

```bash
kubectl get application vprofile -n argocd
kubectl rollout status deployment/vproapp -n default --timeout=300s
kubectl get pods -n default
```

Observed: Argo CD `Synced / Healthy`; `vproapp` rolled out with `0` restarts; successful post-login welcome page screenshot below.

![Browser welcome page after successful login](screenshots/phase8-vprofile-welcome.webp)

## 5. Commit trace: from source change to running container

This lab run provides a good example of **why the Docker tag and Argo CD Git revision are related but not identical**.

### What happened in this run

1. A source code change was committed to the repository.
2. GitHub Actions built a new image and pushed it to Docker Hub as:

```text
docvishnu1/vprofileapp:sha-0c6f1a151f1179e82c6a68636f05a15ace4a0e0d
```

3. The workflow then created a **new GitHub bot commit**:

```text
cc2ec08
```

4. That bot commit updated `helm/vprofile-chart/values.yaml` to use the new image tag.
5. Argo CD synced the application to **commit `cc2ec08`** and then deployed the image tag referenced inside that commit.

### Screenshot proof

#### Argo CD synced revision

![Argo CD synced application and revision](screenshots/phase8-argocd-sync-annotated.png)

#### Docker Hub image tag and digest

![Docker Hub tag and digest](screenshots/phase8-dockerhub-tag-annotated.png)

#### GitHub bot commit updating `values.yaml`

![GitHub values.yaml history for commit cc2ec08](screenshots/phase8-github-values-history-annotated.png)

### How to explain it simply

```text
source commit -> Docker image tag sha-0c6f1a1... -> bot commit cc2ec08 updates Helm values -> Argo CD syncs cc2ec08 -> cluster runs image sha-0c6f1a1...
```

So, if someone asks **"which commit created the container?"**, the answer is: the **source commit** created the container image, but the **Helm bot commit** is the Git revision that Argo CD synced to deploy that image.

**Security caveat:** MySQL root is used by the app and RabbitMQ `guest` remote usage remains demo-only. Use dedicated least-privilege database users and rotated secrets for a real service.
