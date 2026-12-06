# Lab 02: Secure Private S3 Bucket with Versioning

🇺🇸 English | [🇧🇷 Português](#-português)

**Status:** Done ✅

## Objective

Create a private S3 bucket following security best practices, enable versioning, upload the same object twice to produce two versions, and prove that anonymous (unauthenticated) access is denied with **HTTP 403**.

## Architecture

- **Region:** South America (São Paulo), `sa-east-1`
- **Bucket:** `iverson-lab02-secure-2026` (general purpose)
- **Block Public Access:** all four settings enabled
- **ACLs:** disabled (bucket owner enforced)
- **Versioning:** enabled
- **Encryption at rest:** SSE-S3 (AES-256)
- **Bucket policy:** denies any request that does not use TLS (`aws:SecureTransport = false`)
- **Lifecycle rule:** permanently deletes noncurrent versions after 30 days and removes expired delete markers and incomplete multipart uploads
- **Tags:** `Project=aws-cloud-labs`, `Lab=02`

## Bucket Policy (deny non-TLS)

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "DenyInsecureTransport",
      "Effect": "Deny",
      "Principal": "*",
      "Action": "s3:*",
      "Resource": [
        "arn:aws:s3:::iverson-lab02-secure-2026",
        "arn:aws:s3:::iverson-lab02-secure-2026/*"
      ],
      "Condition": {
        "Bool": { "aws:SecureTransport": "false" }
      }
    }
  ]
}
```

## Steps

1. Created the bucket with ACLs disabled, Block Public Access on, versioning enabled and SSE-S3 encryption.
2. Added the bucket policy that denies non-TLS requests.
3. Added a lifecycle rule for noncurrent versions.
4. Uploaded `teste.txt` with the content `versao 1`.
5. Edited the file to `versao 2` and uploaded it again with the same name.
6. Listed the object versions and confirmed two distinct version IDs.
7. Requested the object anonymously with `curl.exe` and received **403 Forbidden**.
8. Generated a presigned URL (5 minutes) and confirmed it returned **200 OK** with the `versao 2` content, even though the bucket is private.
9. Deleted the object and observed the **delete marker** while both versions stayed stored.
10. Cleaned up all versions and delete markers, then deleted the bucket.

## Results

### Two versions of the same object

![Object versions](screenshots/01-versions.png)

### Anonymous access denied (403)

```powershell
curl.exe -i https://iverson-lab02-secure-2026.s3.sa-east-1.amazonaws.com/teste.txt
```

Result: `HTTP/1.1 403 Forbidden` with `AccessDenied`.

![403 Forbidden](screenshots/02-403-forbidden.png)

### Block Public Access enabled

![Block Public Access](screenshots/03-block-public-access.png)

### Delete marker

Deleting an object in a versioned bucket does not remove its data. S3 adds a *delete marker* on top, and the previous versions remain stored.

![Delete marker](screenshots/04-delete-marker.png)

## Key Concepts

| Concept | What it does |
|---|---|
| **Block Public Access** | Account/bucket-level guardrail that overrides any public ACL or policy |
| **Versioning** | Keeps every version of an object; a delete only adds a *delete marker* |
| **SSE-S3** | Encrypts objects at rest with keys managed by S3 |
| **Bucket policy (TLS only)** | Rejects unencrypted HTTP requests (defense in depth) |
| **Presigned URL** | Temporary, signed link that grants access to one object without making it public |
| **Lifecycle rule** | Controls storage growth by expiring old versions automatically |

## Issues Found and How I Fixed Them

- **`Policy has invalid resource`:** I replaced the placeholder with `<Iverson>`, keeping the angle brackets and using a name that was not the bucket's. Fixed by using the exact bucket name in the ARN, with no `<` or `>`.
- **File name with spaces:** the first file was named `teste versao 1.txt`. Versioning only works when the **same key** is uploaded again, so I renamed it to `teste.txt` before uploading both versions.
- **Presigned URL in PowerShell:** the URL contains `&`, so it must be wrapped in double quotes when passed to `curl.exe`.

## Security and Cost

- Bucket is fully private; no public ACLs or public policy.
- Encryption at rest enabled and TLS enforced.
- Only a few bytes stored, so cost is effectively zero.
- Bucket **deleted** at the end (all versions and delete markers removed first).

## What I Learned

- How Block Public Access, ACLs and bucket policies interact.
- How versioning protects against overwrites and accidental deletes.
- The difference between a 403 (exists but denied) and a 404 (not found).
- How to share an object temporarily with a presigned URL without making it public.

---

# 🇧🇷 Português

[🇺🇸 English](#lab-02-secure-private-s3-bucket-with-versioning) | 🇧🇷 Português

**Status:** Concluído ✅

## Objetivo

Criar um bucket S3 privado seguindo boas práticas de segurança, habilitar o versionamento, enviar o mesmo objeto duas vezes para gerar duas versões e provar que o acesso anônimo (sem login) é negado com **HTTP 403**.

## Arquitetura

- **Região:** América do Sul (São Paulo), `sa-east-1`
- **Bucket:** `iverson-lab02-secure-2026` (uso geral)
- **Bloqueio de acesso público:** as quatro opções ativadas
- **ACLs:** desabilitadas (proprietário do bucket aplicado)
- **Versionamento:** habilitado
- **Criptografia em repouso:** SSE-S3 (AES-256)
- **Bucket policy:** nega qualquer requisição que não use TLS (`aws:SecureTransport = false`)
- **Regra de ciclo de vida:** exclui permanentemente versões desatualizadas após 30 dias e remove marcadores de exclusão expirados e uploads multipart incompletos
- **Tags:** `Project=aws-cloud-labs`, `Lab=02`

## Passos realizados

1. Criei o bucket com ACLs desabilitadas, bloqueio de acesso público ativo, versionamento e criptografia SSE-S3.
2. Adicionei a bucket policy que nega requisições sem TLS.
3. Adicionei uma regra de ciclo de vida para versões desatualizadas.
4. Enviei o `teste.txt` com o conteúdo `versao 1`.
5. Editei o arquivo para `versao 2` e enviei de novo com o mesmo nome.
6. Listei as versões do objeto e confirmei dois IDs de versão distintos.
7. Acessei o objeto de forma anônima com `curl.exe` e recebi **403 Forbidden**.
8. Gerei uma URL pré-assinada (5 minutos) e confirmei que ela retornou **200 OK** com o conteúdo `versao 2`, mesmo com o bucket privado.
9. Excluí o objeto e observei o **marcador de exclusão**, com as duas versões ainda armazenadas.
10. Removi todas as versões e marcadores e excluí o bucket.

## Resultados

Os prints estão na seção em inglês acima.

- **Duas versões** do mesmo objeto, com IDs diferentes.
- **403 Forbidden** no acesso anônimo, provando que o bucket é privado.
- **Bloqueio de acesso público** ativado nas quatro opções.
- **Marcador de exclusão** criado ao apagar: excluir em bucket versionado não remove os dados, só adiciona um marcador por cima.

## Conceitos-chave

| Conceito | O que faz |
|---|---|
| **Block Public Access** | Trava em nível de conta/bucket que prevalece sobre qualquer ACL ou policy pública |
| **Versionamento** | Guarda todas as versões; excluir só adiciona um *marcador de exclusão* |
| **SSE-S3** | Criptografa os objetos em repouso com chaves gerenciadas pelo S3 |
| **Bucket policy (só TLS)** | Rejeita requisições HTTP sem criptografia (defesa em profundidade) |
| **URL pré-assinada** | Link temporário e assinado que dá acesso a um objeto sem torná-lo público |
| **Regra de ciclo de vida** | Controla o crescimento do armazenamento expirando versões antigas |

## Problemas encontrados e como resolvi

- **`Policy has invalid resource`:** troquei o placeholder por `<Iverson>`, mantendo os sinais `< >` e usando um nome que não era o do bucket. Corrigi usando o nome exato do bucket no ARN, sem `<` nem `>`.
- **Arquivo com espaços no nome:** o primeiro arquivo se chamava `teste versao 1.txt`. O versionamento só funciona quando a **mesma chave** é enviada de novo, então renomeei para `teste.txt` antes de enviar as duas versões.
- **URL pré-assinada no PowerShell:** a URL contém `&`, então precisa ir entre aspas duplas no `curl.exe`.

## Segurança e custo

- Bucket totalmente privado, sem ACL pública nem policy pública.
- Criptografia em repouso habilitada e TLS obrigatório.
- Poucos bytes armazenados, então o custo é praticamente zero.
- Bucket **excluído** ao final (todas as versões e marcadores removidos antes).

## O que aprendi

- Como Block Public Access, ACLs e bucket policies interagem.
- Como o versionamento protege contra sobrescrita e exclusão acidental.
- A diferença entre 403 (existe, mas negado) e 404 (não encontrado).
- Como compartilhar um objeto temporariamente com URL pré-assinada sem torná-lo público.
