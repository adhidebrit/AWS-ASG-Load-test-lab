# AWS Auto Scaling lab: build, load test, observe

A small web page runs behind an Application Load Balancer (ALB). You push load on it and watch the Auto Scaling group (ASG) add instances.

```
Laptop / CloudShell --HTTP 80--> ALB --> Target group --> EC2 (ASG, 1 to 4)
                                                             |
                 Scaling policy <-- CloudWatch (average CPU)-+
```

## Contents

```
asg-lab/
├── README.md
├── terraform/
│   ├── main.tf, terraform.tfvars.example
│   └── modules/asg_lab/        (steps 1 to 5 + scaling policy)
│       └── templates/user_data.sh.tftpl
└── loadtest/
    ├── Dockerfile
    ├── docker-compose.yml
    └── .env.example
```

## Before you start

- AWS account with MFA; sign in as a non-root user
- An AWS Budgets alert (for example 5 USD)
- Region used here: `us-east-1`
- Terraform 1.5 or later with AWS credentials configured, Docker Desktop, Git Bash
- The ALB, public IPv4 addresses, instances and detailed monitoring cost credits or money. **Destroy the lab the same day.**

## Part A: build with Terraform

If you built the lab by hand, delete those resources first (see Cleanup) so you do not pay for both. Terraform uses the prefix `asg-lab-tf`, so names do not clash.

1. Find your IPs. Run this on your laptop **and** in CloudShell:

   ```bash
   curl https://checkip.amazonaws.com
   ```

   The two differ: the laptop goes out through your internet provider, CloudShell goes out from AWS.

2. Configure and apply:

   ```bash
   cd terraform
   cp terraform.tfvars.example terraform.tfvars   # edit allowed_cidrs
   terraform init
   terraform plan
   terraform apply
   ```

3. Note the `alb_url` output.

## What Terraform creates (same as the console steps 1 to 5)

| Step | Resource | Settings | Console equivalent |
| --- | --- | --- | --- |
| 1 | `alb-sg` | In: HTTP 80 from your IPs. Out: all | EC2 → Security Groups |
| 1 | `web-sg` | In: HTTP 80 from `alb-sg`. Out: all. No SSH | EC2 → Security Groups |
| 2 | IAM role + instance profile | `AmazonSSMManagedInstanceCore` | IAM → Roles |
| 3 | Launch template | Amazon Linux 2023, t3.micro, detailed monitoring, IMDSv2, public IP, user data | EC2 → Launch Templates |
| 4 | Target group | HTTP 80, path `/`, timeout 10 s, interval 15 s, unhealthy after 5 | EC2 → Target Groups |
| 4 | ALB + listener | Internet-facing, HTTP 80 forwards to the target group | EC2 → Load Balancers |
| 5 | Auto Scaling group | min 1, max 4, ELB health check, grace 120 s, warmup 120 s, group metrics | EC2 → Auto Scaling Groups |
| + | Scaling policy | Target tracking, average CPU 50% | ASG → Automatic scaling |

**Manual console order:** security groups, IAM role, launch template (paste the user data script, with the two `${...}` values replaced by `0.1` and a heading), target group (register no instances), ALB, ASG (attach the target group, turn on ELB health checks, desired 1, min 1, max 4), then the scaling policy. The policy is a **separate step**; without it nothing scales.

**User data:** `templates/user_data.sh.tftpl` installs a small Python web server as a systemd service. `/` shows the instance ID and zone. `/load` does the same after burning 0.1 s of CPU. `/load` is only a path the code checks, not a file or folder, and no files on the instance are served.

## Checkpoint (do this before load testing)

1. EC2 → Target Groups → `asg-lab-tf-tg` → **Targets**: status **Healthy** (allow 2 to 3 minutes).
2. Open `alb_url` in your browser: you see an instance ID and zone.

| Symptom | Likely cause | Check |
| --- | --- | --- |
| 504 Gateway Timeout | ALB cannot reach the instance | `web-sg` inbound 80 from `alb-sg`; `alb-sg` outbound |
| 502 Bad Gateway | App refused or broke the connection | `systemctl status web`, `/var/log/cloud-init-output.log` |
| Page hangs | Your IP changed | Update `allowed_cidrs`, then `terraform apply` |
| Session Manager: `ssm.us-east-1.amazonaws.com ... i/o timeout` | No outbound path from instance | `web-sg` outbound all; instance has a public IP |

## Scaling policy: how it behaves

- The policy tries to keep **average CPU of the group** near 50%.
- AWS creates two CloudWatch alarms named `TargetTracking-...`: **AlarmHigh** (scale out) and **AlarmLow** (scale in).
- **Guideline:** CPU usually has to stay above 50% for about **3 consecutive minutes** before an instance is added. A short spike does nothing.
- Scale-in is slower on purpose, usually about **15 minutes** of low CPU.
- A new instance then needs a few minutes to boot and pass health checks; warmup is 120 s.
- The alarm page shows the exact periods and threshold. Trust that over these rules of thumb.

## Apache Bench in brief

`ab` is a small command-line load tester from the Apache HTTP server tools. You do not need to run Apache to use it.

```bash
ab -r -t 600 -n 1000000 -c 5 http://<ALB-DNS>/load
```

| Flag | Meaning |
| --- | --- |
| `-t 600` | Run for up to 600 seconds (duration) |
| `-n 1000000` | Or stop after this many requests; keep it after `-t` |
| `-c 5` | 5 requests in flight at once (concurrency) |
| `-r` | Do not stop on socket receive errors |

### Concurrency and duration in socket terms

A **socket** is one end of a network connection, like one phone line between your laptop and the ALB. For each request, `ab` (without `-k`, keep-alive):

```
open socket (TCP handshake) -> send GET /load -> read the reply -> close
```

- **Concurrency (`-c 5`)**: sockets open **at the same time**. Think of 5 phone lines. When one call ends, `ab` dials again.
- **Duration (`-t 600`)**: how long it keeps redialling.

```
requests per second ≈ concurrency ÷ seconds per request
```

At about 0.5 s per request (India to us-east-1, an estimate), `-c 5` gives about 10 requests per second.

## Part B: load test from CloudShell

CloudShell's IP must be in `allowed_cidrs`. It can change after a restart.

```bash
sudo dnf install -y httpd-tools
ALB=http://PASTE-ALB-DNS-NAME

ab -r -t 600 -n 1000000 -c 1 $ALB/load   # gentle
ab -r -t 600 -n 1000000 -c 2 $ALB/load   # medium
ab -r -t 900 -n 1000000 -c 4 $ALB/load   # heavy
```

CloudShell can time out when idle, so press a key now and then.

## Part C: load test from your laptop with Docker

```bash
cd loadtest
cp .env.example .env        # put your ALB URL in it, no trailing slash
docker compose build        # repeat after any Dockerfile change
```

Add your laptop IP to `allowed_cidrs`. Start Docker Desktop first.

### What the compose values mean

| Syntax | Meaning |
| --- | --- |
| `${ALB_URL:?Set ALB_URL in the .env file}` | Required. If missing or empty, stop and show the message |
| `${DURATION:-600}` | Use 600 seconds if not set |
| `${CONCURRENCY:-5}` | Use 5 if not set |

A value typed before the command applies to that run only.

### Increasing the load

```bash
docker compose run --rm loadtest                                 # gentle, -c 5
CONCURRENCY=10 docker compose run --rm loadtest                  # medium
CONCURRENCY=40 DURATION=900 docker compose run --rm loadtest     # heavy
```

**Way 1, one after another:** press `Ctrl+C`, then run the next command.

**Way 2, add load on top (VS Code):** leave the first test running, click **+** in the Terminal panel to open another Git Bash, `cd` to `loadtest` and run the same kind of command. Concurrency adds up: 10 in tab 1 plus 40 in tab 2 is 50 in flight.

- While tests run in parallel, **do not use `--remove-orphans`**; it can remove the other tab's container.
- List containers: `docker ps -a`. Stop one: `docker stop <id>`. Remove a leftover: `docker rm -f <id>`.

### Lesson learned: `Connection refused (111)`

A run with `-c 80` stopped after only 646 requests:

```
apr_socket_recv: Connection refused (111)
```

`ab` quits on such an error, so CPU touched about 52% briefly and fell, and nothing scaled. The fix was adding **`-r`** to the last line of the `Dockerfile`, then `docker compose build`. 40 concurrency is enough for this lab.

## What to watch and roughly what to expect

| Where | What to look at |
| --- | --- |
| ASG → Monitoring → **EC2** tab | Average CPU Utilization |
| ASG → Monitoring → **Auto Scaling** tab | Desired capacity, In service instances |
| ASG → **Activity** tab | Each launch and terminate, with the reason |
| CloudWatch → **Alarms** | `TargetTracking-...AlarmHigh` / `AlarmLow` state |
| Target group → **Targets** | New instance turns Healthy |
| Browser | Refresh: the instance ID changes |
| `ab` summary | Requests per second, Failed requests, Non-2xx responses |

Graphs are in **UTC** (IST minus 5:30).

These are **estimates**, not measured results. Each 10 requests per second keeps about one vCPU busy; a t3.micro has 2.

| Stage | CloudShell `-c` | Laptop `-c` | Requests/s | CPU on 1 instance | Instances it may settle at |
| --- | --- | --- | --- | --- | --- |
| Gentle | 1 | 5 | about 10 | about 50% | 1, maybe 2 |
| Medium | 2 | 10 | about 20 | near 100% | about 2 |
| Heavy | 4 | 40 | 40 or more | near 100% | up to 4 |

After the group grows, average CPU should **fall**. That is scaling working.

## CPU is high but no new instance

```bash
R=us-east-1; G=asg-lab-tf-asg
aws autoscaling describe-auto-scaling-groups --region $R --auto-scaling-group-names $G \
  --query 'AutoScalingGroups[0].{min:MinSize,max:MaxSize,desired:DesiredCapacity,suspended:SuspendedProcesses[].ProcessName}'
aws autoscaling describe-policies --region $R --auto-scaling-group-name $G \
  --query 'ScalingPolicies[].{type:PolicyType,enabled:Enabled,target:TargetTrackingConfiguration.TargetValue}'
aws cloudwatch describe-alarms --region $R --alarm-name-prefix TargetTracking-$G \
  --query 'MetricAlarms[].{name:AlarmName,state:StateValue,periods:EvaluationPeriods,period:Period}'
aws autoscaling describe-scaling-activities --region $R --auto-scaling-group-name $G \
  --max-items 5 --query 'Activities[].[StartTime,StatusCode,Cause]'
```

Use `G=asg-lab-asg` for the hand-built lab. Check, in order: CPU stayed high for 3 minutes or more; max is 4; a policy exists; no suspended processes; alarm period is 60; activities show no `Failed`.

## Cleanup (same day)

```bash
cd terraform && terraform destroy
```

Built by hand: delete the ASG, ALB, target group, launch template, `web-sg`, `alb-sg`, then the IAM role. Check EC2 and Billing the next day.

## Production notes and interview practice

- At least 2 instances across zones, private subnets, HTTPS with ACM
- Run the app as a non-root user (this lab uses root to stay short)
- Keep instances stateless
- Keep Terraform state in a remote backend with locking

Answer aloud: Why did a short spike not scale? What is instance warmup for? ELB or EC2 health check? Why is scale-in slower? 502 or 504?