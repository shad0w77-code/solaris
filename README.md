<h1 align="center">Solaris 1.00</h1>

<p align="center">
  <strong>Host de streaming de jogos para PC — rebrand completo (<code>Solaris.exe</code> / <code>SolarisService</code>), WebUI limpa em âmbar/dourado, PyroWave, HEVC/AV1 HDR10, DualSense VHF e helper UDP 48100 para a família Eclipse</strong>
</p>

<p align="center">
  <a href="https://github.com/shad0w77-code/solaris/releases/latest">
    <img src="https://img.shields.io/github/v/release/shad0w77-code/solaris?color=F59E0B&label=release&style=flat-square" alt="Release" />
  </a>
  <img src="https://img.shields.io/badge/plataforma-Windows%20x64-0B1220?style=flat-square" alt="Windows x64" />
  <a href="LICENSE">
    <img src="https://img.shields.io/badge/licen%C3%A7a-GPL--3.0-97C459?style=flat-square" alt="Licença GPL-3.0" />
  </a>
</p>

---

## Sobre o Solaris

O **Solaris 1.00** é a edição personalizada para uso diário do host de streaming baseado em [Nonary/Vibepollo](https://github.com/Nonary/Vibepollo) (fork de Apollo/Sunshine), projetada para trabalhar em conjunto com os clientes:

- **[Eclipse Android / Android TV](https://github.com/shad0w77-code/eclipse)**
- **[Eclipse PS5](https://github.com/shad0w77-code/eclipse-ps5)**
- **[Eclipse Windows Portátil](https://github.com/shad0w77-code/eclipse-windows)**

## Rebrand completo no Solaris 1.00

- **Executáveis e serviço nativamente Solaris:**
  - `Solaris.exe` (host principal com ícone Solaris e metadados VERSIONINFO)
  - `tools/solaris-svc.exe` (serviço Windows `SolarisService`)
  - `tools/solaris-display-helper.exe`
  - `tools/solaris-wgc-capture.exe`
  - `tools/solaris-end-stream-hotkey.exe`
  - `tools/solaris-dualsense-haptics.exe` e `tools/solaris-dualsense-audio.dll`
  - `tools/solaris-net-helper.exe` (ícone na bandeja + controle do serviço + UDP `48100`)
- **WebUI única na raiz `/`:** removida duplicação `/v2/`, `web-legacy` e ícones antigos `apollo-*`.
- **Mais leve:** compilado sem `libwebrtc.dll` (`-DSUNSHINE_ENABLE_WEBRTC=OFF`).
- **Configuração e migração automática:** usa `config/solaris.conf`, `config/solaris_state.json` e `config/solaris.log` — se encontrar `sunshine.conf` / `sunshine_state.json` da instalação anterior, copia automaticamente na primeira execução.
- **Drivers assinados intactos:** os drivers dentro de `drivers/` (`sunshine/`, `sudovda/`, `vhf-gamepad/`) preservam seus nomes originais para manter as assinaturas digitais do Windows válidas.
- **Streaming de baixa latência:** suporte a **PyroWave**, **H.264**, **HEVC**, **AV1**, **HDR10**, display virtual automático e **DualSense VHF**.

## Como instalar / atualizar

1. Baixe e extraia **`Solaris-1.0.0-Windows-x64.zip`** (ex.: em `C:\Program Files\Solaris`). Se estiver atualizando, preserve sua pasta `config\`.
2. Execute **`scripts\install-service.bat`** como Administrador (para/remove os serviços legados `sunshinesvc` / `ApolloService` e cria/inicia `SolarisService`).
3. Execute **`scripts\add-firewall-rule.bat`** como Administrador (libera `Solaris.exe` e a porta `UDP 48100`).
4. Acesse `https://127.0.0.1:47990/` para configurar ou parear seus dispositivos Eclipse.

## Dica: reconhecimento nativo como DualSense (PS5)

Para que jogos no PC reconheçam o controle do PS5 como **DualSense** em vez de DualShock 4 (via ViGEmBus legado):

1. Acesse `https://127.0.0.1:47990/` → **Configurações → Entrada**.
2. Defina **Gamepad** como **`vhf`** (ou adicione `gamepad = vhf` em `config\solaris.conf`).
3. Reinicie o serviço **`SolarisService`** (pelo ícone na bandeja ou `Restart-Service SolarisService`).

*(Em jogos da Steam com suporte nativo ao DualSense, desative o Steam Input para exibir ícones de PS5 e gatilhos adaptativos.)*

## Conteúdo da Release

- **`Solaris-1.0.0-Windows-x64.zip`:** pacote runtime do Solaris 1.00 **sem pasta `config/`** (nenhuma credencial, certificado ou configuração pessoal é incluída).
- **`SHA256SUMS.txt`:** checksum SHA-256 do arquivo ZIP.

## Build (manual)

O workflow `.github/workflows/build-solaris-windows.yml` roda **exclusivamente por disparo manual (`workflow_dispatch`)** — nunca dispara automaticamente em push, PR ou agendamento.

## Créditos e Licença

- Baseado em [Nonary/Vibepollo](https://github.com/Nonary/Vibepollo), **Apollo** e **LizardByte/Sunshine**.
- Licenciado sob **GPL-3.0** — veja [LICENSE](LICENSE).
