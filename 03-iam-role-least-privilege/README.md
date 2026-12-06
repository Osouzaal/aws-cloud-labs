# Lab 03: IAM Role with Least Privilege (EC2 + S3 + Session Manager)

🇺🇸 English | [🇧🇷 Português](#-português)

**Status:** Done ✅

## Objective

Give an EC2 instance access to **one** S3 bucket, with **read-only** permissions, using an IAM role instead of access keys. Connect to the instance with **Session Manager** (no SSH, no key pair, no inbound ports) and prove the boundary: allowed actions work, everything else is denied, and the denial is recorded in CloudTrail.

## Architecture

```
You (browser) ──► Session Manager (SSM) ──► EC2 "lab-iam" (no inbound rules)
                                               │
                                               │ temporary credentials (instance profile)
                                               ▼
                                        IAM role "lab-ec2-s3-role"
                                          ├─ lab-s3-read (custom, least privilege)
                                          └─ AmazonSSMManagedInstanceCore (AWS managed)
                                               │
                                               ▼
                                        S3 bucket "lab-bucket-iverson" (private)
                                               │
                                               ▼
                                        CloudTrail (audit of the API calls)
```

| Resource | Details |
|---|---|
| **Region** | South America (São Paulo), `sa-east-1` |
| **S3 bucket** | `lab-bucket-iverson`, Block Public Access on, default encryption (SSE-S3) |
| **IAM policy** | `lab-s3-read`, customer managed |
| **IAM role** | `lab-ec2-s3-role`, trusted entity: EC2 |
| **EC2 instance** | `lab-iam`, `t3.micro`, Amazon Linux 2023, public IP, **no key pair**, **no inbound rules** |

## The Policy

Only two actions, scoped to a single bucket. `ListBucket` applies to the **bucket** ARN and `GetObject` applies to the **objects** (`/*`).

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": ["s3:GetObject", "s3:ListBucket"],
      "Resource": [
        "arn:aws:s3:::lab-bucket-iverson",
        "arn:aws:s3:::lab-bucket-iverson/*"
      ]
    }
  ]
}
```

## Steps

1. **Bucket:** created `lab-bucket-iverson` with Block Public Access on and default encryption, then uploaded `teste.txt`.
2. **Policy:** created the customer-managed policy `lab-s3-read` with the JSON above.
3. **Role:** created `lab-ec2-s3-role` (trusted entity: EC2) and attached `lab-s3-read` and `AmazonSSMManagedInstanceCore`.
4. **Instance:** launched `lab-iam` with no key pair, no inbound security group rules, and the role attached as the instance profile.
5. **Access:** connected through EC2 > Connect > **Session Manager**.
6. **Tests:** verified the identity, ran the allowed actions, then ran the actions that must be denied.
7. **Audit:** looked up the denied call in CloudTrail Event history.

## Commands

```bash
export AWS_DEFAULT_REGION=sa-east-1
export BUCKET=lab-bucket-iverson

# Which identity am I using?
aws sts get-caller-identity

# Allowed: list the bucket and read the object
cd /tmp
aws s3 ls "s3://$BUCKET"
aws s3 cp "s3://$BUCKET/teste.txt" .
cat teste.txt

# Denied: write to the bucket and list all buckets
echo novo > novo.txt
aws s3 cp novo.txt "s3://$BUCKET/novo.txt"
aws s3 ls
```

## Results

| Action | Permission needed | Result |
|---|---|---|
| `aws sts get-caller-identity` | none | ✅ `assumed-role/lab-ec2-s3-role/...` (temporary credentials) |
| `aws s3 ls s3://lab-bucket-iverson` | `s3:ListBucket` | ✅ lists `teste.txt` |
| `aws s3 cp s3://lab-bucket-iverson/teste.txt .` | `s3:GetObject` | ✅ downloaded, content `teste 1` |
| `aws s3 cp novo.txt s3://lab-bucket-iverson/novo.txt` | `s3:PutObject` | ❌ `AccessDenied` |
| `aws s3 ls` (all buckets) | `s3:ListAllMyBuckets` | ❌ `AccessDenied` |

The denied calls fail with *"no identity-based policy allows the action"*: anything not explicitly allowed is denied by default.

### Screenshots

**IAM role with both policies attached**

![Role policies](screenshots/01-iam-role-policies.png)

**Custom policy `lab-s3-read`**

![Policy summary](screenshots/02-iam-policy-lab-s3-read.png)

**Identity used by the instance**

![Caller identity](screenshots/03-sts-caller-identity.png)

**Allowed: list and read**

![Read allowed](screenshots/04-s3-read-allowed.png)

**Denied: write and list all buckets**

![Write denied](screenshots/05-s3-write-list-denied.png)

### Audit trail: the denial recorded in CloudTrail

![CloudTrail events](screenshots/06-cloudtrail-listbuckets.png)

![CloudTrail event detail](screenshots/07-cloudtrail-detail.png)

The denied `ListBuckets` call appears in CloudTrail Event history with `errorCode: AccessDenied` under `assumed-role/lab-ec2-s3-role`, which confirms the denial was recorded and attributed to the right role. It was logged in `us-east-1` even though the lab runs in `sa-east-1`, because `ListBuckets` is a global S3 call. The `root` entries are my own browsing in the S3 console. Object-level calls such as `GetObject` and `PutObject` are data events and are not logged unless a trail with S3 data events is enabled.

## Troubleshooting

### 1. Session Manager would not connect ("instance is not connected")

- **Symptom:** the Connect button showed the instance as not connected to Systems Manager, and the SSM Agent logged that it could not get credentials.
- **Cause:** the role only had `lab-s3-read`. Without `AmazonSSMManagedInstanceCore`, the SSM Agent has no permission to register the instance with Systems Manager.
- **Fix:** attached `AmazonSSMManagedInstanceCore` to `lab-ec2-s3-role` and restarted the instance. After it registered, Session Manager connected.
- **Takeaway:** the S3 permissions and the Session Manager permissions are separate. The instance needs both.

### 2. `aws s3 cp` failed with `AWS_ERROR_NO_PERMISSION` while `aws s3 ls` worked

- **Symptom:** listing the bucket worked, but the download failed with `download failed ... (AWS_ERROR_NO_PERMISSION): User does not have permission to perform the requested action`. Creating a local file also failed with `sh: novo.txt: Permission denied`.
- **Cause:** it looked like an IAM problem, but it was a **local filesystem permission**. The session started in a directory the user could not write to, so the CLI could not save the downloaded file. The policy was correct and never changed.
- **How I confirmed it:** `echo novo > novo.txt` also failed locally. After `cd /tmp`, the same `aws s3 cp` succeeded with no policy change.
- **Takeaway:** read the error carefully. An IAM denial says *"not authorized to perform: s3:..."*, while this one was about the local disk. Check where the failure happens before changing policies.

## Key Concepts

| Concept | Why it matters |
|---|---|
| **IAM role + instance profile** | The instance gets temporary credentials automatically, so there are no access keys to leak or rotate |
| **Least privilege** | Only `GetObject` and `ListBucket`, on one bucket. The `AccessDenied` results are the proof |
| **Implicit deny** | Anything not explicitly allowed is denied, so `PutObject` and `ListAllMyBuckets` fail without any `Deny` statement |
| **Bucket ARN vs object ARN** | `ListBucket` targets `arn:aws:s3:::bucket`, `GetObject` targets `arn:aws:s3:::bucket/*` |
| **Session Manager** | Shell access without SSH, key pairs or inbound ports, controlled by IAM |
| **CloudTrail** | Audit log of API calls. Management events are recorded by default, S3 object-level calls need data events enabled |

## Security and Cost

- No access keys, no key pair, no inbound security group rules.
- Bucket is private with encryption enabled.
- Read-only access to a single bucket.
- Cost is a few cents (`t3.micro` plus public IPv4 for under a couple of hours). CloudTrail Event history is free.
- Cleanup order: terminate the instance, empty and delete the bucket, then delete the role and the policy. CloudTrail events remain available for 90 days after the resources are deleted.

## What I Learned

- Roles give EC2 temporary credentials, so there are no static keys to manage.
- How to scope a policy to one bucket and why bucket and object ARNs differ.
- That `AccessDenied` is the evidence that no extra privilege is granted, and CloudTrail is where it is recorded.
- How to reach an instance with Session Manager and no open ports.
- How to tell an IAM denial from a local permission error before changing the wrong thing.
- The difference between CloudTrail management events and data events.

---

# 🇧🇷 Português

[🇺🇸 English](#lab-03-iam-role-with-least-privilege-ec2--s3--session-manager) | 🇧🇷 Português

**Status:** Concluído ✅

## Objetivo

Dar a uma instância EC2 acesso a **um único** bucket S3, somente leitura, usando uma role IAM em vez de chaves de acesso. Conectar na instância pelo **Session Manager** (sem SSH, sem par de chaves, sem portas de entrada) e provar o limite: o que é permitido funciona, todo o resto é negado e a negação fica registrada no CloudTrail.

## Arquitetura

| Recurso | Detalhes |
|---|---|
| **Região** | América do Sul (São Paulo), `sa-east-1` |
| **Bucket S3** | `lab-bucket-iverson`, bloqueio de acesso público ativo, criptografia padrão (SSE-S3) |
| **Policy IAM** | `lab-s3-read`, gerenciada pelo cliente |
| **Role IAM** | `lab-ec2-s3-role`, entidade confiável: EC2 |
| **Instância EC2** | `lab-iam`, `t3.micro`, Amazon Linux 2023, IP público, **sem par de chaves**, **sem regras de entrada** |

O diagrama está na seção em inglês acima.

## A Policy

Apenas duas ações, restritas a um bucket. `ListBucket` vale para o ARN do **bucket** e `GetObject` vale para os **objetos** (`/*`). O JSON está na seção em inglês.

## Passos realizados

1. **Bucket:** criei o `lab-bucket-iverson` com bloqueio de acesso público e criptografia padrão e enviei o `teste.txt`.
2. **Policy:** criei a policy gerenciada pelo cliente `lab-s3-read` com o JSON acima.
3. **Role:** criei a `lab-ec2-s3-role` (entidade confiável: EC2) e anexei `lab-s3-read` e `AmazonSSMManagedInstanceCore`.
4. **Instância:** subi a `lab-iam` sem par de chaves, sem regras de entrada no security group e com a role como perfil de instância.
5. **Acesso:** conectei por EC2 > Conectar > **Session Manager**.
6. **Testes:** conferi a identidade, rodei as ações permitidas e depois as que devem ser negadas.
7. **Auditoria:** procurei a chamada negada no Histórico de eventos do CloudTrail.

## Resultados

| Ação | Permissão necessária | Resultado |
|---|---|---|
| `aws sts get-caller-identity` | nenhuma | ✅ `assumed-role/lab-ec2-s3-role/...` (credenciais temporárias) |
| `aws s3 ls s3://lab-bucket-iverson` | `s3:ListBucket` | ✅ lista o `teste.txt` |
| `aws s3 cp s3://lab-bucket-iverson/teste.txt .` | `s3:GetObject` | ✅ baixado, conteúdo `teste 1` |
| `aws s3 cp novo.txt s3://lab-bucket-iverson/novo.txt` | `s3:PutObject` | ❌ `AccessDenied` |
| `aws s3 ls` (todos os buckets) | `s3:ListAllMyBuckets` | ❌ `AccessDenied` |

As chamadas negadas falham com *"no identity-based policy allows the action"*: tudo que não é permitido de forma explícita é negado por padrão. Os prints estão na seção em inglês.

### Trilha de auditoria (CloudTrail)

A chamada `ListBuckets` negada aparece no Histórico de eventos do CloudTrail com `errorCode: AccessDenied` sob `assumed-role/lab-ec2-s3-role`, confirmando que a negação foi registrada e atribuída à role correta. Ela foi registrada em `us-east-1`, embora o lab rode em `sa-east-1`, porque `ListBuckets` é uma chamada global do S3. Os registros `root` são a minha navegação no console do S3. Chamadas em objetos, como `GetObject` e `PutObject`, são eventos de dados e não são registradas sem uma trail com data events do S3.

## Troubleshooting

### 1. O Session Manager não conectava ("instance is not connected")

- **Sintoma:** o botão Conectar mostrava a instância como não conectada ao Systems Manager, e o SSM Agent registrava que não conseguia obter credenciais.
- **Causa:** a role tinha só a `lab-s3-read`. Sem a `AmazonSSMManagedInstanceCore`, o SSM Agent não tem permissão para registrar a instância no Systems Manager.
- **Solução:** anexei a `AmazonSSMManagedInstanceCore` à `lab-ec2-s3-role` e reiniciei a instância. Depois que ela se registrou, o Session Manager conectou.
- **Aprendizado:** as permissões do S3 e as do Session Manager são separadas. A instância precisa das duas.

### 2. `aws s3 cp` falhava com `AWS_ERROR_NO_PERMISSION` enquanto `aws s3 ls` funcionava

- **Sintoma:** listar o bucket funcionava, mas o download falhava com `download failed ... (AWS_ERROR_NO_PERMISSION)`. Criar um arquivo local também falhava com `sh: novo.txt: Permission denied`.
- **Causa:** parecia problema de IAM, mas era **permissão do sistema de arquivos local**. A sessão abriu num diretório onde o usuário não podia gravar, então a CLI não conseguia salvar o arquivo baixado. A policy estava correta e nunca foi alterada.
- **Como confirmei:** o `echo novo > novo.txt` também falhava localmente. Depois do `cd /tmp`, o mesmo `aws s3 cp` funcionou sem mudar a policy.
- **Aprendizado:** ler o erro com atenção. Uma negação de IAM diz *"not authorized to perform: s3:..."*, e este era sobre o disco local. Descubra onde a falha acontece antes de mexer nas policies.

## Conceitos-chave

| Conceito | Por que importa |
|---|---|
| **Role IAM + instance profile** | A instância recebe credenciais temporárias automaticamente, sem chaves para vazar ou rotacionar |
| **Menor privilégio** | Só `GetObject` e `ListBucket`, em um bucket. Os `AccessDenied` são a prova |
| **Negação implícita** | O que não é permitido é negado, então `PutObject` e `ListAllMyBuckets` falham sem nenhum `Deny` |
| **ARN do bucket vs do objeto** | `ListBucket` usa `arn:aws:s3:::bucket`, `GetObject` usa `arn:aws:s3:::bucket/*` |
| **Session Manager** | Acesso ao shell sem SSH, par de chaves ou portas de entrada, controlado por IAM |
| **CloudTrail** | Registro de auditoria das chamadas de API. Eventos de gerenciamento são gravados por padrão, e chamadas em objetos do S3 exigem data events |

## Segurança e custo

- Sem chaves de acesso, sem par de chaves, sem regras de entrada no security group.
- Bucket privado e com criptografia.
- Acesso somente leitura a um único bucket.
- Custo de poucos centavos (`t3.micro` mais IPv4 público por pouco tempo). O Histórico de eventos do CloudTrail é gratuito.
- Ordem da limpeza: encerrar a instância, esvaziar e excluir o bucket, depois excluir a role e a policy. Os eventos do CloudTrail continuam disponíveis por 90 dias depois que os recursos são apagados.

## O que aprendi

- Roles dão credenciais temporárias ao EC2, então não há chaves estáticas para gerenciar.
- Como restringir uma policy a um bucket e por que o ARN do bucket e o do objeto são diferentes.
- Que o `AccessDenied` é a evidência de que não há privilégio extra, e o CloudTrail é onde ele fica registrado.
- Como acessar uma instância com Session Manager e nenhuma porta aberta.
- Como diferenciar uma negação de IAM de um erro de permissão local antes de mexer no lugar errado.
- A diferença entre eventos de gerenciamento e eventos de dados no CloudTrail.
