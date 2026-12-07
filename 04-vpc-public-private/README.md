# Lab 04 — VPC with Public and Private Subnets (AWS)

**Language / Idioma:** [🇬🇧 English](#-english) · [🇧🇷 Português (BR)](#-português-br)

---

<a id="-english"></a>
# 🇬🇧 English

## 1. Objective

Build, by hand in the AWS Console, a **custom network (VPC)** with two subnets and prove, with real tests, the difference between a **public** and a **private** subnet:

- **Public subnet** → has a route to an Internet Gateway (IGW), so its instances can be reached from the internet (when they also have a public IP and the Security Group allows it).
- **Private subnet** → has **no** route to the internet. It can only be reached from inside the VPC.

> **Interview sentence:** *a subnet is public because of its route table, not because of its name.*

### What this lab teaches
VPC, CIDR planning, subnets, route tables, Internet Gateway, Security Groups (including SG-to-SG references), EC2, SSH with agent forwarding (jump host / bastion pattern), validation with positive and negative tests, and clean-up order.

## 2. Architecture

```mermaid
flowchart TB
  NET(("Internet")) --> IGW["lab-igw (Internet Gateway)"]
  subgraph VPC["lab-vpc - 10.0.0.0/16 - sa-east-1"]
    subgraph PUB["lab-public - 10.0.1.0/24 - sa-east-1a - route: 0.0.0.0/0 to IGW"]
      A["lab04-public-a - 10.0.1.193 - public IP - web-sg - nginx"]
    end
    subgraph PRIV["lab-private - 10.0.2.0/24 - sa-east-1a - route: local only"]
      B["lab04-private-b - 10.0.2.123 - no public IP - private-sg"]
    end
  end
  IGW --> A
  A -- "SSH 22, ICMP, TCP 8080 (allowed by SG reference)" --> B
```

## 3. Resources summary

| Resource | Name | Value |
|---|---|---|
| Region / AZ | — | `sa-east-1` (São Paulo) / `sa-east-1a` |
| VPC | `lab-vpc` | `10.0.0.0/16` |
| Subnet | `lab-public` | `10.0.1.0/24`, auto-assign public IPv4 **enabled** |
| Subnet | `lab-private` | `10.0.2.0/24`, auto-assign public IPv4 **disabled** |
| Route table | `lab-public-rt` | `10.0.0.0/16 local` + `0.0.0.0/0 → lab-igw`, associated to `lab-public` |
| Route table | `lab-private-rt` | `10.0.0.0/16 local` only, associated to `lab-private` |
| Internet Gateway | `lab-igw` | attached to `lab-vpc` |
| Security Group | `web-sg` | in: SSH 22 from *My IP*, HTTP 80 from `0.0.0.0/0` |
| Security Group | `private-sg` | in: SSH 22, ICMP, TCP 8080 — all with **source = web-sg** |
| EC2 | `lab04-public-a` | Amazon Linux 2023, t3.micro, nginx via user data |
| EC2 | `lab04-private-b` | Amazon Linux 2023, t3.micro, no user data |
| Key pair | `lab-key` | `.pem` kept **outside** the repo |

## 4. IP addressing plan — what I typed by hand and why

### 4.1 Typed manually (design decisions)

| Value | Where | Why this value |
|---|---|---|
| `10.0.0.0/16` | VPC CIDR | `10.0.0.0/8` is a private range (RFC 1918), never routed on the internet. A `/16` gives 65,536 addresses: plenty of room to grow, and it is the classic size used in AWS examples. Must be between `/16` and `/28` in AWS. |
| `10.0.1.0/24` | `lab-public` | A `/24` = 256 addresses (**251 usable**: AWS reserves 5 per subnet — network, VPC router, DNS, future use, broadcast). Third octet `1` = "public tier", easy to remember. |
| `10.0.2.0/24` | `lab-private` | Same size, next block, **no overlap** with the public one. Third octet `2` = "private tier". |
| Why not the suggested `10.0.0.0/20`? | Console placeholder | It is only a grey suggestion. A `/20` (4,096 addresses) would **overlap** with `10.0.2.0/24` and AWS rejects overlapping subnets. It would also waste address space. |
| `0.0.0.0/0` → `lab-igw` | `lab-public-rt` | "Default route": anything that is not inside the VPC goes to the internet. This single line is what makes a subnet public. |
| `10.0.0.0/16 local` | both route tables | Created automatically. Lets every subnet in the VPC talk to each other. It cannot be deleted and wins over `0.0.0.0/0` (longest prefix match). |
| *My IP* (`x.x.x.x/32`) | `web-sg` SSH | Only my current public IP may SSH in. `/32` = exactly one address. Never use `0.0.0.0/0` for SSH. My ISP IP changes, so it must be refreshed if SSH times out. |
| `0.0.0.0/0` | `web-sg` HTTP 80 | A web server must be reachable by anyone on the internet. |
| Source = `web-sg` (an SG ID, not an IP) | `private-sg` rules | "Allow traffic from any instance that wears the web-sg". Works even if IPs change, and nothing else can reach the private instance. |

### 4.2 Assigned automatically (not my choice)

| Value | Source | Notes |
|---|---|---|
| `10.0.1.193` (A) and `10.0.2.123` (B) | DHCP of the subnet | Random free address inside the subnet range. Stays the same across stop/start. |
| Public IPv4 of A (`<PUBLIC_IP_A>`) | Amazon public pool, via *auto-assign public IP* | **Changes** every time the instance is stopped/started. For a fixed address you need an Elastic IP. Public IPv4 is billed per hour. |
| Public IPv4 of B | **None (expected)** | A private instance must have an empty public IPv4 field. |

## 5. Step by step

> Always check the **region (top-right corner of the console)**. Resources created in another region cannot see `lab-vpc`.

### Part 1 — VPC and route tables
- **What:** create `lab-vpc` (`10.0.0.0/16`) and two empty route tables, `lab-public-rt` and `lab-private-rt`.
- **Why:** the VPC is the isolated network; separate route tables are what will later make one subnet public and the other private.
- **Screenshots:** `04-01`, `04-02`

![VPC](screenshots/04-01-vpc-criada.png)
![Route tables](screenshots/04-02-route-tables-criadas.png)

### Part 2 — Subnets
1. **Rename** the existing `10.0.2.0/24` subnet to `lab-private` (pencil icon next to the name).
2. **Create** `lab-public`: VPC `lab-vpc` (check the ID is *not* the default VPC), AZ `sa-east-1a`, CIDR `10.0.1.0/24`.
3. **Auto-assign public IPv4:** select `lab-public` → Actions → *Edit subnet settings* → enable *auto-assign public IPv4*. On `lab-private` leave it **off**.

- **Why:** two tiers in different CIDR blocks; auto-assign saves us from attaching a public IP manually every time an instance launches in the public tier.
- **Checkpoint:** filtering by `lab` shows 2 subnets in `lab-vpc`: `lab-public 10.0.1.0/24` and `lab-private 10.0.2.0/24`, both in `sa-east-1a`.

![Subnets](screenshots/04-03-subnets-criadas.png)
![Auto-assign](screenshots/04-04-auto-assign-publica.png)

### Part 3 — Internet Gateway
- Create `lab-igw`, then Actions → *Attach to VPC* → `lab-vpc`.
- **Why:** the IGW is the door between the VPC and the internet. Created but detached it does nothing.
- **Checkpoint:** state **Attached**, with `lab-vpc` in the VPC column.

![IGW](screenshots/04-05-igw-attached.png)

### Part 4 — Route tables
**4.1 `lab-public-rt`:** add route `0.0.0.0/0 → lab-igw`; associate **only** `lab-public`.
**4.2 `lab-private-rt`:** add **no route**; associate **only** `lab-private`.

- **Why:** this is the heart of the lab. The route `0.0.0.0/0 → IGW` is the only difference between public and private.
- **Checkpoint:** public RT has `10.0.0.0/16 local` + `0.0.0.0/0 igw-…` (Active). Private RT has **only** `10.0.0.0/16 local`.

![Public RT routes](screenshots/04-06-rt-publica-rotas.png)
![Public RT association](screenshots/04-07-rt-publica-associacao.png)
![Private RT routes — the most important print](screenshots/04-08-rt-privada-rotas.png)
![Private RT association](screenshots/04-09-rt-privada-associacao.png)

### Part 5 — Security Groups
**`web-sg`** (in `lab-vpc`): inbound SSH 22 from *My IP*, HTTP 80 from `0.0.0.0/0`; outbound default.
**`private-sg`** (in `lab-vpc`): inbound SSH 22, All ICMP-IPv4, custom TCP 8080 — **source = `web-sg`** in all three.

- **Why:** Security Groups are stateful, instance-level firewalls with deny-by-default for inbound. Referencing a SG instead of an IP means "only machines in the web tier may talk to me", the standard pattern for multi-tier apps.
- **Checkpoint:** the *Source* column of `private-sg` shows `sg-…` (web-sg's ID) in the 3 rules.

![web-sg inbound](screenshots/04-10-web-sg-inbound.png)
![private-sg inbound](screenshots/04-11-private-sg-inbound.png)

### Part 6 — Instances
**A (`lab04-public-a`)** — AMI Amazon Linux 2023, t3.micro, key pair `lab-key`; network: `lab-vpc`, `lab-public`, auto-assign public IP **Enable**, SG `web-sg`; user data:
```bash
#!/bin/bash
dnf install -y nginx
systemctl enable --now nginx
echo 'Lab 04 - instancia publica A' > /usr/share/nginx/html/index.html
```
**B (`lab04-private-b`)** — same AMI/type/key; network: `lab-vpc`, `lab-private`, auto-assign public IP **Disable**, SG `private-sg`; **no user data** (it has no internet to download packages).

- **Why user data on A only:** it runs once at first boot and installs a web server so we have something to test. B cannot reach the internet, so `dnf install` would fail.
- **Checkpoint:** both *Running* with 2/2 checks passed; A has a public IP, B has only `10.0.2.x` and an **empty** public IPv4 field.

![A network](screenshots/04-12-instancia-a-rede.png)
![B network (empty public IPv4)](screenshots/04-13-instancia-b-rede.png)
![Instances running](screenshots/04-14-instancias-running.png)

### Part 7 — Validation (positive and negative tests)

| # | Test | Command (where) | Expected | What it proves |
|---|---|---|---|---|
| 7.1 | A from the internet | `curl http://<PUBLIC_IP_A>` (my PC) | `Lab 04 - instancia publica A` | IGW + route + public IP + `web-sg` port 80 all work |
| 7.2 | B from the internet | — (B has no public IP) | nothing to test | print 04-13 is the proof |
| 7.3 | Jump A → B | `ssh -A -i lab-key.pem ec2-user@<PUBLIC_IP_A>`, then `ping -c 3 10.0.2.123`, `ssh ec2-user@10.0.2.123` | ping 3/3, shell on B | local route + `private-sg` rules (ICMP, SSH from web-sg) |
| 7.4 | B without internet | `curl -m 5 https://example.com` (on B) | timeout | `lab-private-rt` has no `0.0.0.0/0` |
| 7.5 | SG → SG | on B: `python3 -m http.server 8080`; on A: `curl http://10.0.2.123:8080` | directory listing | only members of `web-sg` may reach port 8080 |
| 7.6 | Optional | Reachability Analyzer A → B TCP 22 | Reachable (~US$0.10 per analysis) | AWS confirms the path |

SSH setup used (WSL2 Ubuntu, key copied to the Linux home, **not** `/mnt/c`):
```bash
cp /mnt/c/Users/<USER>/Downloads/lab-key.pem ~/
chmod 400 lab-key.pem
eval "$(ssh-agent -s)"
ssh-add lab-key.pem
ssh -A -i lab-key.pem ec2-user@<PUBLIC_IP_A>
```
`-A` forwards the *authentication* (not the file) so the `.pem` never gets copied to the server.

![curl to A](screenshots/04-15-curl-publica.png)
![SSH on A and ping B](screenshots/04-16-ssh-na-a-ping-b.png)
![Inside B](screenshots/04-17-ssh-dentro-da-b.png)
![B without internet](screenshots/04-18-b-sem-internet-timeout.png)
![A to B on 8080](screenshots/04-19-curl-a-para-b-8080.png)

### Part 8 — Clean-up (order matters)
1. Terminate both instances and wait for *Terminated*.
2. Delete `private-sg`, then `web-sg`.
3. Detach and delete `lab-igw`.
4. Delete both route tables (remove associations first if needed).
5. Delete both subnets.
6. Delete `lab-vpc`.
7. Next day, check **Billing**.

**Why this order:** each resource depends on the next. Running instances hold network interfaces in the subnets and SGs; an attached IGW cannot be deleted while public IPs use it; subnets cannot be deleted while they have interfaces; a VPC cannot be deleted while anything is inside it. Also delete any leftover VPC created by mistake in another region.

![Clean-up](screenshots/04-21-limpeza.png)

## 6. Real issues I hit (lessons learned)

| Issue | Cause | Fix / lesson |
|---|---|---|
| Resources "invisible" to each other | Console was switched between `us-east-1` and `sa-east-1`; a stray VPC was created in Virginia | Everything must live in **one region**. Check the top-right corner constantly. |
| Two subnets named `lab-public` | The pre-existing `10.0.2.0/24` subnet had the wrong name | Rename it to `lab-private` first, then create the real `lab-public`. |
| Private instance B received a public IP | Auto-assign was enabled on the `10.0.2.0/24` subnet while it was still called `lab-public` | Disable auto-assign on `lab-private`, then stop/start B (private IP stays). Naming order matters. B still had **no internet**: a public IP without a route is useless — again, public = route table. |
| `Could not resolve hostname ip_publico_da_a` | I pasted the placeholder instead of the real IP | Replace placeholders before running. |
| `Unprotected private key file` risk | `chmod` does nothing on Windows drives (`/mnt/c`) | Copy the `.pem` to the Linux home (`~`) and `chmod 400`. |
| PowerShell asks about script execution on `curl` | `curl` in PowerShell is an alias of `Invoke-WebRequest` | Answer yes, or use `curl.exe` / `-UseBasicParsing`. |
| SSH warnings (host authenticity, post-quantum) | First connection to a host / older server key exchange | Authenticity: type `yes` once. Post-quantum notice is informational. |

## 7. Troubleshooting guide

| Symptom | Check |
|---|---|
| SSH to A times out | `0.0.0.0/0 → igw` in `lab-public-rt`; RT associated with `10.0.1.0/24`; A has a public IP; SSH rule in `web-sg` uses your **current** IP (it changes). |
| `curl` to A hangs | nginx may still be installing (wait 1–2 min); HTTP 80 rule present in `web-sg`. |
| Ping A → B fails | ICMP rule missing in `private-sg` with source `web-sg`. |
| `Permission denied (publickey)` on B | Forgot `ssh-add` or `-A`; `ssh-agent` is **per terminal**, so repeat it in every new window. |
| `Unprotected private key file` | `chmod 400 lab-key.pem` and keep the file in the Linux filesystem. |
| B shows a public IP | Auto-assign still enabled in `lab-private`; disable it and stop/start B (or relaunch with *Disable*). |
| Can't delete a resource | Follow the clean-up order; look for dependencies (ENIs, associations, attached IGW). |

## 8. Real-world uses and next steps
- Web tier public, application/database tier private (the standard 3-tier layout).
- A jump host (bastion) is the old pattern; in production prefer **SSM Session Manager** or **EC2 Instance Connect Endpoint**, with no inbound SSH at all.
- To give B **outbound-only** internet (updates, packages): a **NAT Gateway** in the public subnet + route `0.0.0.0/0 → nat-…` in `lab-private-rt` (it has an hourly cost).
- Use **2 AZs** per tier for high availability (this lab uses one for simplicity).
- Add an Application Load Balancer, VPC endpoints for S3, and later rebuild all of this in Terraform (lab 07).

## 9. Security and cost notes
- **Never commit the `.pem`** (`*.pem` must be in `.gitignore`).
- Blur the **AWS account ID** and **public IPs** in screenshots before publishing.
- Public IPv4 addresses, NAT Gateways and Reachability Analyzer cost money; always clean up and check Billing.

## 10. Screenshots index
All files live in `screenshots/`: `04-01-vpc-criada.png`, `04-02-route-tables-criadas.png`, `04-03-subnets-criadas.png`, `04-04-auto-assign-publica.png`, `04-05-igw-attached.png`, `04-06-rt-publica-rotas.png`, `04-07-rt-publica-associacao.png`, `04-08-rt-privada-rotas.png`, `04-09-rt-privada-associacao.png`, `04-10-web-sg-inbound.png`, `04-11-private-sg-inbound.png`, `04-12-instancia-a-rede.png`, `04-13-instancia-b-rede.png`, `04-14-instancias-running.png`, `04-15-curl-publica.png`, `04-16-ssh-na-a-ping-b.png`, `04-17-ssh-dentro-da-b.png`, `04-18-b-sem-internet-timeout.png`, `04-19-curl-a-para-b-8080.png`, `04-21-limpeza.png` (+ optional `04-20-reachability-analyzer.png`).

---

<a id="-português-br"></a>
# 🇧🇷 Português (BR)

## 1. Objetivo

Construir à mão, no Console da AWS, uma **rede própria (VPC)** com duas sub-redes e provar, com testes reais, a diferença entre sub-rede **pública** e **privada**:

- **Sub-rede pública** → tem rota para um Internet Gateway (IGW); suas instâncias podem ser acessadas pela internet (se tiverem IP público e o Security Group permitir).
- **Sub-rede privada** → **não** tem rota para a internet. Só é alcançada de dentro da VPC.

> **Frase para entrevista:** *a sub-rede é pública por causa da route table, não pelo nome.*

### O que este lab ensina
VPC, planejamento de CIDR, sub-redes, route tables, Internet Gateway, Security Groups (inclusive referência de SG para SG), EC2, SSH com encaminhamento de agente (padrão jump host / bastion), testes positivos e negativos e a ordem correta de limpeza.

## 2. Arquitetura

```mermaid
flowchart TB
  NET(("Internet")) --> IGW["lab-igw (Internet Gateway)"]
  subgraph VPC["lab-vpc - 10.0.0.0/16 - sa-east-1"]
    subgraph PUB["lab-public - 10.0.1.0/24 - sa-east-1a - rota: 0.0.0.0/0 para o IGW"]
      A["lab04-public-a - 10.0.1.193 - IP publico - web-sg - nginx"]
    end
    subgraph PRIV["lab-private - 10.0.2.0/24 - sa-east-1a - rota: somente local"]
      B["lab04-private-b - 10.0.2.123 - sem IP publico - private-sg"]
    end
  end
  IGW --> A
  A -- "SSH 22, ICMP, TCP 8080 (liberado por referencia de SG)" --> B
```

## 3. Resumo dos recursos

| Recurso | Nome | Valor |
|---|---|---|
| Região / AZ | — | `sa-east-1` (São Paulo) / `sa-east-1a` |
| VPC | `lab-vpc` | `10.0.0.0/16` |
| Sub-rede | `lab-public` | `10.0.1.0/24`, IPv4 público automático **ligado** |
| Sub-rede | `lab-private` | `10.0.2.0/24`, IPv4 público automático **desligado** |
| Route table | `lab-public-rt` | `10.0.0.0/16 local` + `0.0.0.0/0 → lab-igw`, associada à `lab-public` |
| Route table | `lab-private-rt` | só `10.0.0.0/16 local`, associada à `lab-private` |
| Internet Gateway | `lab-igw` | anexado à `lab-vpc` |
| Security Group | `web-sg` | entrada: SSH 22 do *Meu IP*, HTTP 80 de `0.0.0.0/0` |
| Security Group | `private-sg` | entrada: SSH 22, ICMP, TCP 8080 — todas com **origem = web-sg** |
| EC2 | `lab04-public-a` | Amazon Linux 2023, t3.micro, nginx via user data |
| EC2 | `lab04-private-b` | Amazon Linux 2023, t3.micro, sem user data |
| Par de chaves | `lab-key` | `.pem` guardado **fora** do repositório |

## 4. Plano de endereçamento IP — o que digitei manualmente e por quê

### 4.1 Digitados manualmente (decisões de projeto)

| Valor | Onde | Por que este valor |
|---|---|---|
| `10.0.0.0/16` | CIDR da VPC | `10.0.0.0/8` é faixa privada (RFC 1918), nunca roteada na internet. Um `/16` dá 65.536 endereços: muito espaço para crescer e é o tamanho clássico dos exemplos AWS. Na AWS o tamanho precisa estar entre `/16` e `/28`. |
| `10.0.1.0/24` | `lab-public` | `/24` = 256 endereços (**251 utilizáveis**: a AWS reserva 5 por sub-rede — rede, roteador da VPC, DNS, uso futuro e broadcast). Terceiro octeto `1` = "camada pública", fácil de lembrar. |
| `10.0.2.0/24` | `lab-private` | Mesmo tamanho, bloco seguinte, **sem sobreposição** com a pública. Terceiro octeto `2` = "camada privada". |
| Por que não o `10.0.0.0/20` sugerido? | Placeholder do console | É só uma sugestão em cinza. Um `/20` (4.096 endereços) **sobrepõe** a `10.0.2.0/24` e a AWS rejeita sub-redes sobrepostas. Além disso, desperdiça espaço. |
| `0.0.0.0/0` → `lab-igw` | `lab-public-rt` | "Rota padrão": tudo que não é da VPC vai para a internet. Esta única linha é o que torna a sub-rede pública. |
| `10.0.0.0/16 local` | as duas route tables | Criada automaticamente. Permite que todas as sub-redes da VPC conversem. Não pode ser apagada e vence a `0.0.0.0/0` (prefixo mais específico). |
| *Meu IP* (`x.x.x.x/32`) | SSH do `web-sg` | Só o meu IP público atual pode entrar por SSH. `/32` = exatamente um endereço. Nunca use `0.0.0.0/0` em SSH. O IP da operadora muda, então é preciso refazer se o SSH der timeout. |
| `0.0.0.0/0` | HTTP 80 do `web-sg` | Um servidor web precisa ser acessível por qualquer pessoa na internet. |
| Origem = `web-sg` (ID de SG, não IP) | regras do `private-sg` | "Aceite tráfego de qualquer instância que use o web-sg". Funciona mesmo se os IPs mudarem e nada mais alcança a instância privada. |

### 4.2 Atribuídos automaticamente (não foram escolha minha)

| Valor | Origem | Observações |
|---|---|---|
| `10.0.1.193` (A) e `10.0.2.123` (B) | DHCP da sub-rede | Endereço livre qualquer dentro da faixa. Permanece igual em stop/start. |
| IPv4 público da A (`<IP_PUBLICO_DA_A>`) | Pool público da Amazon, via *auto-assign* | **Muda** a cada stop/start. Para IP fixo é preciso um Elastic IP. IPv4 público é cobrado por hora. |
| IPv4 público da B | **Nenhum (esperado)** | Instância privada deve ter o campo de IPv4 público vazio. |

## 5. Passo a passo

> Confira sempre a **região (canto superior direito do console)**. Recursos criados em outra região não enxergam a `lab-vpc`.

### Parte 1 — VPC e route tables
- **O que:** criar a `lab-vpc` (`10.0.0.0/16`) e duas route tables vazias, `lab-public-rt` e `lab-private-rt`.
- **Por quê:** a VPC é a rede isolada; route tables separadas é o que depois torna uma sub-rede pública e a outra privada.
- **Prints:** `04-01`, `04-02`

![VPC](screenshots/04-01-vpc-criada.png)
![Route tables](screenshots/04-02-route-tables-criadas.png)

### Parte 2 — Sub-redes
1. **Renomear** a sub-rede `10.0.2.0/24` existente para `lab-private` (lápis ao lado do nome).
2. **Criar** a `lab-public`: VPC `lab-vpc` (confira que o ID **não** é o da VPC padrão), AZ `sa-east-1a`, CIDR `10.0.1.0/24`.
3. **IPv4 público automático:** selecione a `lab-public` → Ações → *Editar configurações da sub-rede* → habilite. Na `lab-private` deixe **desligado**.

- **Por quê:** duas camadas em blocos CIDR diferentes; o auto-assign evita anexar IP público manualmente a cada instância lançada na camada pública.
- **Checkpoint:** filtrando por `lab` aparecem 2 sub-redes na `lab-vpc`: `lab-public 10.0.1.0/24` e `lab-private 10.0.2.0/24`, ambas em `sa-east-1a`.

![Sub-redes](screenshots/04-03-subnets-criadas.png)
![Auto-assign](screenshots/04-04-auto-assign-publica.png)

### Parte 3 — Internet Gateway
- Criar o `lab-igw` e depois Ações → *Associar à VPC* → `lab-vpc`.
- **Por quê:** o IGW é a porta entre a VPC e a internet. Criado e não associado, não faz nada.
- **Checkpoint:** estado **Attached**, com a `lab-vpc` na coluna da VPC.

![IGW](screenshots/04-05-igw-attached.png)

### Parte 4 — Route tables
**4.1 `lab-public-rt`:** adicionar rota `0.0.0.0/0 → lab-igw`; associar **somente** a `lab-public`.
**4.2 `lab-private-rt`:** **não** adicionar rota; associar **somente** a `lab-private`.

- **Por quê:** este é o coração do lab. A rota `0.0.0.0/0 → IGW` é a única diferença entre pública e privada.
- **Checkpoint:** a RT pública tem `10.0.0.0/16 local` + `0.0.0.0/0 igw-…` (Active). A RT privada tem **só** `10.0.0.0/16 local`.

![Rotas da RT pública](screenshots/04-06-rt-publica-rotas.png)
![Associação da RT pública](screenshots/04-07-rt-publica-associacao.png)
![Rotas da RT privada — o print mais importante](screenshots/04-08-rt-privada-rotas.png)
![Associação da RT privada](screenshots/04-09-rt-privada-associacao.png)

### Parte 5 — Security Groups
**`web-sg`** (na `lab-vpc`): entrada SSH 22 do *Meu IP*, HTTP 80 de `0.0.0.0/0`; saída padrão.
**`private-sg`** (na `lab-vpc`): entrada SSH 22, Todos os ICMP-IPv4, TCP personalizado 8080 — **origem = `web-sg`** nas três.

- **Por quê:** Security Groups são firewalls *stateful* no nível da instância, com entrada negada por padrão. Referenciar um SG em vez de um IP significa "só máquinas da camada web falam comigo", o padrão de aplicações em múltiplas camadas.
- **Checkpoint:** a coluna *Origem* do `private-sg` mostra `sg-…` (ID do web-sg) nas 3 regras.

![web-sg entrada](screenshots/04-10-web-sg-inbound.png)
![private-sg entrada](screenshots/04-11-private-sg-inbound.png)

### Parte 6 — Instâncias
**A (`lab04-public-a`)** — AMI Amazon Linux 2023, t3.micro, par de chaves `lab-key`; rede: `lab-vpc`, `lab-public`, IP público automático **Habilitar**, SG `web-sg`; dados do usuário:
```bash
#!/bin/bash
dnf install -y nginx
systemctl enable --now nginx
echo 'Lab 04 - instancia publica A' > /usr/share/nginx/html/index.html
```
**B (`lab04-private-b`)** — mesma AMI/tipo/chave; rede: `lab-vpc`, `lab-private`, IP público automático **Desabilitar**, SG `private-sg`; **sem dados do usuário** (não tem internet para baixar pacotes).

- **Por que user data só na A:** roda uma vez no primeiro boot e instala um servidor web para termos o que testar. A B não alcança a internet, então o `dnf install` falharia.
- **Checkpoint:** as duas *Em execução* com 2/2 verificações; a A tem IP público, a B só `10.0.2.x` e o campo de IPv4 público **vazio**.

![Rede da A](screenshots/04-12-instancia-a-rede.png)
![Rede da B (IPv4 público vazio)](screenshots/04-13-instancia-b-rede.png)
![Instâncias em execução](screenshots/04-14-instancias-running.png)

### Parte 7 — Validação (testes positivos e negativos)

| # | Teste | Comando (onde) | Esperado | O que prova |
|---|---|---|---|---|
| 7.1 | A pela internet | `curl http://<IP_PUBLICO_DA_A>` (meu PC) | `Lab 04 - instancia publica A` | IGW + rota + IP público + porta 80 do `web-sg` funcionam |
| 7.2 | B pela internet | — (B não tem IP público) | nada a testar | o print 04-13 é a prova |
| 7.3 | Salto A → B | `ssh -A -i lab-key.pem ec2-user@<IP_PUBLICO_DA_A>`, depois `ping -c 3 10.0.2.123` e `ssh ec2-user@10.0.2.123` | ping 3/3, shell na B | rota local + regras do `private-sg` (ICMP, SSH vindo do web-sg) |
| 7.4 | B sem internet | `curl -m 5 https://example.com` (na B) | timeout | a `lab-private-rt` não tem `0.0.0.0/0` |
| 7.5 | SG → SG | na B: `python3 -m http.server 8080`; na A: `curl http://10.0.2.123:8080` | listagem do diretório | só membros do `web-sg` alcançam a porta 8080 |
| 7.6 | Opcional | Reachability Analyzer A → B TCP 22 | Reachable (~US$ 0,10 por análise) | a AWS confirma o caminho |

Preparo do SSH usado (WSL2 Ubuntu, chave copiada para a home do Linux, **não** em `/mnt/c`):
```bash
cp /mnt/c/Users/<USUARIO>/Downloads/lab-key.pem ~/
chmod 400 lab-key.pem
eval "$(ssh-agent -s)"
ssh-add lab-key.pem
ssh -A -i lab-key.pem ec2-user@<IP_PUBLICO_DA_A>
```
O `-A` encaminha a *autenticação* (não o arquivo), então o `.pem` nunca é copiado para o servidor.

![curl na A](screenshots/04-15-curl-publica.png)
![SSH na A e ping na B](screenshots/04-16-ssh-na-a-ping-b.png)
![Dentro da B](screenshots/04-17-ssh-dentro-da-b.png)
![B sem internet](screenshots/04-18-b-sem-internet-timeout.png)
![A para B na 8080](screenshots/04-19-curl-a-para-b-8080.png)

### Parte 8 — Limpeza (a ordem importa)
1. Encerrar as duas instâncias e esperar *Encerrada*.
2. Excluir o `private-sg` e depois o `web-sg`.
3. Desassociar e excluir o `lab-igw`.
4. Excluir as duas route tables (remova antes as associações, se precisar).
5. Excluir as duas sub-redes.
6. Excluir a `lab-vpc`.
7. No dia seguinte, conferir o **Billing**.

**Por que esta ordem:** cada recurso depende do próximo. Instâncias rodando seguram interfaces de rede nas sub-redes e nos SGs; um IGW associado não pode ser excluído enquanto IPs públicos o usam; sub-redes não podem ser excluídas com interfaces dentro; uma VPC não pode ser excluída com algo dentro. Exclua também qualquer VPC criada por engano em outra região.

![Limpeza](screenshots/04-21-limpeza.png)

## 6. Problemas reais que enfrentei (lições aprendidas)

| Problema | Causa | Correção / lição |
|---|---|---|
| Recursos "invisíveis" entre si | O console alternou entre `us-east-1` e `sa-east-1`; foi criada uma VPC solta na Virgínia | Tudo precisa estar em **uma região só**. Confira o canto superior direito sempre. |
| Duas sub-redes chamadas `lab-public` | A sub-rede `10.0.2.0/24` pré-existente estava com o nome errado | Renomear para `lab-private` primeiro e só depois criar a `lab-public` de verdade. |
| A instância privada B recebeu IP público | O auto-assign foi habilitado na sub-rede `10.0.2.0/24` quando ela ainda se chamava `lab-public` | Desabilitar o auto-assign na `lab-private` e dar stop/start na B (o IP privado se mantém). A ordem dos nomes importa. A B continuou **sem internet**: IP público sem rota não serve para nada — de novo, público = route table. |
| `Could not resolve hostname ip_publico_da_a` | Colei o placeholder em vez do IP real | Trocar os placeholders antes de rodar. |
| Risco de `Unprotected private key file` | `chmod` não funciona em discos do Windows (`/mnt/c`) | Copiar o `.pem` para a home do Linux (`~`) e `chmod 400`. |
| PowerShell pergunta sobre execução de script no `curl` | `curl` no PowerShell é alias de `Invoke-WebRequest` | Responder sim, ou usar `curl.exe` / `-UseBasicParsing`. |
| Avisos do SSH (autenticidade do host, pós-quântico) | Primeira conexão a um host / troca de chaves do servidor mais antiga | Autenticidade: digitar `yes` uma vez. O aviso pós-quântico é apenas informativo. |

## 7. Guia de troubleshooting

| Sintoma | O que conferir |
|---|---|
| SSH na A dá timeout | `0.0.0.0/0 → igw` na `lab-public-rt`; RT associada à `10.0.1.0/24`; A com IP público; regra SSH do `web-sg` com o seu IP **atual** (ele muda). |
| `curl` na A trava | O nginx pode estar instalando (espere 1–2 min); regra HTTP 80 no `web-sg`. |
| Ping A → B falha | Falta a regra ICMP no `private-sg` com origem `web-sg`. |
| `Permission denied (publickey)` na B | Faltou `ssh-add` ou o `-A`; o `ssh-agent` é **por terminal**, repita em cada janela nova. |
| `Unprotected private key file` | `chmod 400 lab-key.pem` e manter o arquivo no sistema de arquivos do Linux. |
| B mostra IP público | Auto-assign ainda ligado na `lab-private`; desligue e dê stop/start na B (ou relance com *Desabilitar*). |
| Não consigo excluir um recurso | Siga a ordem de limpeza; procure dependências (ENIs, associações, IGW associado). |

## 8. Usos no mundo real e próximos passos
- Camada web pública, camada de aplicação/banco privada (o layout clássico de 3 camadas).
- Jump host (bastion) é o padrão antigo; em produção prefira **SSM Session Manager** ou **EC2 Instance Connect Endpoint**, sem SSH de entrada.
- Para dar à B internet **somente de saída** (updates, pacotes): **NAT Gateway** na sub-rede pública + rota `0.0.0.0/0 → nat-…` na `lab-private-rt` (tem custo por hora).
- Usar **2 AZs** por camada para alta disponibilidade (este lab usa uma por simplicidade).
- Adicionar um Application Load Balancer, VPC endpoints para S3 e depois refazer tudo em Terraform (lab 07).

## 9. Notas de segurança e custo
- **Nunca suba o `.pem`** (`*.pem` precisa estar no `.gitignore`).
- Borre o **ID da conta AWS** e os **IPs públicos** nos prints antes de publicar.
- IPv4 público, NAT Gateway e Reachability Analyzer custam dinheiro; limpe tudo e confira o Billing.

## 10. Índice de prints
Todos na pasta `screenshots/`: `04-01-vpc-criada.png`, `04-02-route-tables-criadas.png`, `04-03-subnets-criadas.png`, `04-04-auto-assign-publica.png`, `04-05-igw-attached.png`, `04-06-rt-publica-rotas.png`, `04-07-rt-publica-associacao.png`, `04-08-rt-privada-rotas.png`, `04-09-rt-privada-associacao.png`, `04-10-web-sg-inbound.png`, `04-11-private-sg-inbound.png`, `04-12-instancia-a-rede.png`, `04-13-instancia-b-rede.png`, `04-14-instancias-running.png`, `04-15-curl-publica.png`, `04-16-ssh-na-a-ping-b.png`, `04-17-ssh-dentro-da-b.png`, `04-18-b-sem-internet-timeout.png`, `04-19-curl-a-para-b-8080.png`, `04-21-limpeza.png` (+ opcional `04-20-reachability-analyzer.png`).
