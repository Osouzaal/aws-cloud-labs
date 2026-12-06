# Lab 01: Web Server on AWS with EC2 + Nginx

🇺🇸 English | [🇧🇷 Português](#-português)

**Status:** Done ✅

## Objective

Launch a web server on an EC2 instance, control access with a Security Group, connect over SSH, and understand in practice the difference between **timeout** and **connection refused** errors.

## Architecture

- **Region:** South America (São Paulo), `sa-east-1`
- **Instance:** `lab-web`, type `t3.micro`
- **OS:** Amazon Linux 2023
- **Storage:** 8 GiB gp3, encrypted
- **Network:** default VPC, auto-assigned public IP
- **Access:** key pair `lab-key` (RSA, .pem)
- **Security Group:** SSH (22) and HTTP (80), both restricted to my IP
- **Provisioning:** *User Data* script that installs and starts nginx (see [`user-data.sh`](user-data.sh))

## User Data

```bash
#!/bin/bash
dnf install -y nginx
systemctl enable --now nginx
echo '<h1>Hello from my AWS lab</h1>' > /usr/share/nginx/html/index.html
```

## Steps

1. Created the `lab-web` instance from the console (EC2 > Launch instance).
2. Configured the Security Group with SSH (22) and HTTP (80).
3. Pasted the User Data script to install nginx automatically.
4. Validated the site in the browser and with `curl.exe`.
5. Connected via SSH with `ssh -i .\lab-key.pem ec2-user@<IP>` and checked the service with `systemctl status nginx` and `curl localhost`.
6. Ran two error tests (below).
7. Terminated the instance at the end to avoid costs.

## Result

Site running at `http://<public-IP>`, displaying "Hello from my AWS lab".

![Site working](screenshots/01-site-funcionando.png)

![Security Group rules](screenshots/02-security-group.png)

## Error Tests

### 1. Timeout (curl error 28)

**How I triggered it:** removed the HTTP (port 80) inbound rule from the Security Group and ran:

```powershell
curl.exe -m 5 http://<IP>
```

**Result:** `curl: (28) Connection timed out after 5015 milliseconds`

![Timeout](screenshots/03-timeout.png)

**What it means:** the packet never reaches the server. The Security Group (firewall) drops the traffic and nothing responds.

### 2. Connection refused (curl error 7)

**How I triggered it:** stopped nginx inside the instance (`sudo systemctl stop nginx`) and ran curl from outside:

```powershell
curl.exe http://<IP>
```

**Result:** `curl: (7) Failed to connect to <IP>:80 ... Could not connect to server`

![Connection refused](screenshots/04-connection-refused.png)

**What it means:** the packet reaches the instance, but no service is listening on port 80, so the connection is actively refused.

### How to tell them apart

| Symptom | Likely cause | Where to look |
|---|---|---|
| **Timeout** | Firewall blocking (Security Group, NACL, wrong source IP) | Security Group inbound rules |
| **Connection refused** | Service stopped or listening on another port | `systemctl status`, `ss -tlnp` |

## Issues Found and How I Fixed Them

- **`ERR_NAME_NOT_RESOLVED` in the browser:** I had typed the placeholder `ip` instead of the real address. Fixed by using the instance's public IPv4.
- **SSH timeout:** the Security Group had no rule for port 22. I added SSH with source "My IP" and the connection worked.
- **Note:** with "My IP" as the source, if the ISP changes my IP the access gets blocked and the rule must be updated.
- **Git push rejected (GH007):** GitHub blocked the push because the commit exposed my private email. Fixed by using the GitHub noreply address in Git and amending the commit.

## Security and Cost

- `.pem` key kept outside the repository and never pushed to GitHub (`*.pem` in `.gitignore`).
- SSH and HTTP restricted to my IP.
- Encrypted volume.
- No Elastic IP, NAT Gateway or Load Balancer.
- Instance **terminated** at the end (running instances = 0, volumes = 0, Elastic IPs = 0).

## What I Learned

- The full flow of creating and accessing an EC2 instance.
- How Security Groups control inbound traffic.
- Using User Data to automate initial configuration.
- Network troubleshooting: timeout vs connection refused.
- Cost and security best practices in a lab environment.

---

# 🇧🇷 Português

[🇺🇸 English](#lab-01-web-server-on-aws-with-ec2--nginx) | 🇧🇷 Português

**Status:** Concluído ✅

## Objetivo

Subir um servidor web em uma instância EC2, controlar o acesso com Security Group, acessar por SSH e entender na prática a diferença entre os erros **timeout** e **connection refused**.

## Arquitetura

- **Região:** América do Sul (São Paulo), `sa-east-1`
- **Instância:** `lab-web`, tipo `t3.micro`
- **Sistema:** Amazon Linux 2023
- **Armazenamento:** 8 GiB gp3, criptografado
- **Rede:** VPC padrão, IP público automático
- **Acesso:** par de chaves `lab-key` (RSA, .pem)
- **Security Group:** SSH (22) e HTTP (80), ambos restritos ao meu IP
- **Provisionamento:** script em *User Data* que instala e inicia o nginx (veja [`user-data.sh`](user-data.sh))

## Passos realizados

1. Criei a instância `lab-web` pelo console (EC2 > Executar instância).
2. Configurei o Security Group com SSH (22) e HTTP (80).
3. Colei o script de User Data para instalar o nginx automaticamente.
4. Validei o site no navegador e com `curl.exe`.
5. Conectei por SSH com `ssh -i .\lab-key.pem ec2-user@<IP>` e conferi o serviço com `systemctl status nginx` e `curl localhost`.
6. Fiz dois testes de erro (abaixo).
7. Encerrei a instância ao final para não gerar custo.

## Resultado

Site funcionando em `http://<IP-público>`, exibindo "Hello from my AWS lab". Os prints estão na seção em inglês acima.

## Testes de erro

### 1. Timeout (erro 28)

**Como provoquei:** removi a regra de entrada HTTP (porta 80) do Security Group e rodei:

```powershell
curl.exe -m 5 http://<IP>
```

**Resultado:** `curl: (28) Connection timed out after 5015 milliseconds`

**O que significa:** o pacote não chega ao servidor. O Security Group (firewall) descarta o tráfego e não há nenhuma resposta.

### 2. Connection refused (erro 7)

**Como provoquei:** parei o nginx dentro da instância (`sudo systemctl stop nginx`) e rodei o curl de fora:

```powershell
curl.exe http://<IP>
```

**Resultado:** `curl: (7) Failed to connect to <IP>:80 ... Could not connect to server`

**O que significa:** o pacote chega à instância, mas não há nenhum serviço escutando na porta 80, então a conexão é recusada ativamente.

### Como diferenciar

| Sintoma | Causa provável | Onde investigar |
|---|---|---|
| **Timeout** | Firewall bloqueando (Security Group, NACL, IP errado) | Regras de entrada do Security Group |
| **Connection refused** | Serviço parado ou escutando em outra porta | `systemctl status`, `ss -tlnp` |

## Problemas encontrados e como resolvi

- **`ERR_NAME_NOT_RESOLVED` no navegador:** eu havia digitado `ip` literalmente em vez do endereço real. Corrigi usando o IPv4 público da instância.
- **SSH com timeout:** o Security Group não tinha regra para a porta 22. Adicionei SSH com origem "Meu IP" e a conexão funcionou.
- **Dica:** com origem "Meu IP", se o provedor trocar o IP, o acesso é bloqueado e a regra precisa ser atualizada.
- **Push rejeitado no Git (GH007):** o GitHub bloqueou o push porque o commit expunha meu e-mail privado. Corrigi usando o e-mail noreply do GitHub no Git e refazendo o commit.

## Segurança e custo

- Chave `.pem` guardada fora do repositório e nunca enviada ao GitHub (`*.pem` no `.gitignore`).
- SSH e HTTP restritos ao meu IP.
- Volume criptografado.
- Sem Elastic IP, NAT Gateway ou Load Balancer.
- Instância **encerrada** ao final (instâncias em execução = 0, volumes = 0, IPs elásticos = 0).

## O que aprendi

- Fluxo completo de criar e acessar uma EC2.
- Como o Security Group controla o tráfego de entrada.
- Uso de User Data para automatizar a configuração inicial.
- Diagnóstico de problemas de rede: timeout vs connection refused.
- Boas práticas de custo e segurança em ambiente de laboratório.
