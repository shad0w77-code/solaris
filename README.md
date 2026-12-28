<h1 align="center">Solaris 1.00</h1>

<p align="center">
  <strong>Host de streaming de jogos para PC — WebUI limpa em âmbar/dourado, PyroWave, HEVC/AV1 HDR10, DualSense VHF, display virtual automático e helper UDP 48100 para a família Eclipse</strong>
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

## O que muda no Solaris 1.00

- **Identidade visual âmbar/dourado:** ícone próprio na área de trabalho e na bandeja do sistema, WebUI em português (`pt-BR`) e inglês.
- **WebUI mais leve e direta:** removidos módulos desnecessários no dia a dia (*Integrações*, *Token API*, *Manutenção*, *Stream no navegador* e *Estatísticas* pesadas).
- **Ícone na bandeja com controle do serviço:** acesso rápido à WebUI e opção para reiniciar o serviço Solaris diretamente pela bandeja.
- **Helper de rede UDP `48100` integrado:** responde nativamente aos testes reais de latência, perda e banda dos clientes **Eclipse** (PS5, Android e Windows).
- **Streaming de baixa latência:** suporte a **PyroWave**, **H.264**, **HEVC**, **AV1**, **HDR10**, display virtual automático compatível com resolução/Hz do cliente e driver virtual **VHF DualSense**.

## Dica: reconhecimento nativo como DualSense (PS5)

Para que jogos no PC reconheçam o controle do PS5 como **DualSense** em vez de DualShock 4 (via ViGEmBus legado):

1. Acesse `https://127.0.0.1:47990/` → **Configurações → Entrada**.
2. Defina **Gamepad** como **`Solaris Virtual Gamepad (vhf)`** (ou adicione `gamepad = vhf` em `config/sunshine.conf`).
3. Reinicie o serviço **Solaris**.

*(Em jogos da Steam com suporte nativo ao DualSense, desative o Steam Input para exibir ícones de PS5 e gatilhos adaptativos.)*

## Conteúdo da Release

- **`Solaris-1.0.0-Windows-x64.zip`:** pacote runtime do Solaris 1.00 **sem pasta `config/`** (nenhuma credencial, certificado ou configuração pessoal é incluída).

## Créditos e Licença

- Baseado em [Nonary/Vibepollo](https://github.com/Nonary/Vibepollo), **Apollo** e **LizardByte/Sunshine**.
- Licenciado sob **GPL-3.0** — veja [LICENSE](LICENSE).
