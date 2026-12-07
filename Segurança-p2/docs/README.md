# Como recriar a máquina virtual com o cenário vulnerável

Passo a passo para montar do zero a VM `ubuntu-lab` e deixá-la no **cenário
vulnerável** usado na atividade de **Pentest e Hardening em Linux** — ou seja,
a máquina insegura, pronta para os testes e para as correções do checklist de
15 itens.

- **Curso:** Segurança da Informação — UNIT — Prof. Me. Felipe Lima
- **Equipe:** Daniel de Oliveira Mendonça Mota e Wilia Francisco da Silva
- **Host:** Windows 11
- **VM:** Ubuntu Server 26.04.1 LTS, no VirtualBox

Todos os caminhos de scripts abaixo partem da pasta `Segurança-p2/`.

> **Atenção:** o script `cenario_vulneravel.sh` enfraquece a máquina de
> propósito. Use **somente** nesta VM de laboratório, em rede isolada. Nunca
> numa máquina real ou com dados de verdade.

---

## 0. O que você precisa antes

1. **VirtualBox** instalado no Windows:
   ```powershell
   winget install Oracle.VirtualBox
   ```
2. **ISO do Ubuntu Server 26.04.1 LTS** (`ubuntu-26.04.1-live-server-amd64.iso`),
   baixada do site oficial do Ubuntu, numa pasta sem acentos no caminho
   (por exemplo `C:\Users\<voce>\Downloads`).
3. Os scripts da pasta `scripts/`:
   - `criar_vm.ps1` — cria a VM no VirtualBox (roda no Windows)
   - `cenario_vulneravel.sh` — deixa a VM insegura de propósito (roda na VM)

---

## 1. Criar a VM

No PowerShell do Windows, dentro da pasta `scripts/`:

```powershell
powershell -ExecutionPolicy Bypass -File criar_vm.ps1 -Iso "C:\Users\<voce>\Downloads\ubuntu-26.04.1-live-server-amd64.iso"
```

O script cria a VM `ubuntu-lab` com:

- 2 GB de RAM, 2 CPUs, disco de 25 GB;
- **Placa 1 = NAT** (internet, para instalar pacotes) com redirecionamento
  `127.0.0.1:2222` → `22` da VM (serve para SSH/SCP a partir do Windows);
- **Placa 2 = host-only** (rede isolada Windows ↔ VM, usada no pentest).

Depois, ligue a VM (pelo VirtualBox, botão **Iniciar**, ou pelo comando que o
script mostra no final).

---

## 2. Instalar o Ubuntu Server

Siga o instalador do Ubuntu. Pontos que importam:

- **Idioma do instalador:** escolha **English**. O idioma português (pt-PT)
  muda o layout do teclado e isso atrapalha a digitação da senha depois.
- **Perfil / usuário administrativo:** use o nome **`analista`**.
  Não use `admin` (é nome reservado e o instalador recusa).
- **OpenSSH:** marque a opção **Install OpenSSH server** durante a instalação.
- **Snaps / Ubuntu Pro:** pode pular, não são necessários.
- **Senha:** use uma senha só com letras e números na instalação, para evitar
  problema de layout de teclado.

Ao terminar, reinicie e faça login como `analista`.

### Rede host-only (IP fixo 192.168.56.10)

Na VM, crie o arquivo de rede da segunda placa:

```bash
sudo nano /etc/netplan/60-hostonly.yaml
```

Conteúdo (confira o nome da placa com `ip a`; costuma ser `enp0s8`):

```yaml
network:
  version: 2
  ethernets:
    enp0s8:
      addresses: [192.168.56.10/24]
```

Aplique e confira:

```bash
sudo netplan apply
ip a        # deve mostrar 192.168.56.10 na placa host-only
```

No Windows, a placa host-only fica com `192.168.56.1`. Teste do Windows:

```powershell
ping 192.168.56.10
```

---

## 3. Snapshot da instalação limpa

Antes de bagunçar a VM, salve o estado limpo. No VirtualBox, com a VM
**desligada** ou **pausada**: menu **Máquina → Tirar Snapshot**.

Sugestão de nome: `01-instalacao-limpa`.

> Se o snapshot "ao vivo" falhar (erro `VERR_SSM_TOO_MANY_PASSES`), pause a VM
> primeiro e tire o snapshot com ela pausada.

Assim, para refazer o cenário vulnerável outra vez, basta restaurar este
snapshot e repetir os passos 4 e 5.

---

## 4. Copiar o script para a VM

Do PowerShell do Windows, na pasta `scripts/`:

```powershell
scp -P 2222 cenario_vulneravel.sh analista@127.0.0.1:~/
```

> Dica: se o caminho atual tiver acento (como `segurança`), o `scp` pode
> falhar. Copie o script antes para uma pasta sem acento, por exemplo
> `C:\Users\<voce>\lab`, e rode o `scp` de lá.

---

## 5. Montar o cenário vulnerável

Na VM, com a internet ainda ligada (placa NAT) para instalar os pacotes:

```bash
sudo bash cenario_vulneravel.sh --sim-eu-sei-o-que-estou-fazendo
```

A flag longa é obrigatória, de propósito, para o script não rodar por engano.
Ele instala e desconfigura serviços (Apache, FTP anônimo, Telnet, rpcbind),
cria contas fracas, abre permissões de arquivos e deixa os 15 problemas do
checklist.

Confira que o Telnet e o FTP subiram:

```bash
sudo ss -tulpn | grep -E ':(21|23)\b'
```

Tire um snapshot: `02-cenario-vulneravel`.

**Pronto.** A VM está no cenário vulnerável. A partir daqui seguem os testes
(pentest) e as correções (hardening), que estão no relatório técnico e no
checklist preenchido.

---

## Portas e endereços

| O quê | Valor |
|---|---|
| IP da VM (host-only) | 192.168.56.10 |
| IP do Windows (host-only) | 192.168.56.1 |
| SSH/SCP do Windows para a VM | `127.0.0.1:2222` (NAT) |
| Usuário administrativo | `analista` |

## Como refazer ou desfazer

- **Refazer o cenário vulnerável:** restaure o snapshot `01-instalacao-limpa` no
  VirtualBox e repita os passos 4 e 5.
- **Apagar a VM inteira:** **Máquina → Remover → Excluir todos os arquivos**.
