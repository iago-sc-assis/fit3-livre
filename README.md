# Fit3 Livre 0.1 — protótipo iOS

Companheiro independente, gratuito e de código aberto (GPL-3.0-only) para Galaxy Fit3 **SM-R390** e iPhone. Perfil-alvo: iPhone 14 Pro, iOS 27, instalação pelo Windows.

**Não é um IPA pronto.** Este pacote contém o código-fonte e um fluxo de compilação em macOS. Nenhuma compilação nativa nem teste físico desta versão foi realizado. Não altera o firmware da pulseira. Não é afiliado à Samsung nem à Apple.

## O que foi implementado nesta versão

- Comunicação BLE, pareamento e reconexão do projeto original; avisos de chamada e seleção de mostradores existentes.
- Ação do Atalhos `Enviar à Fit3 Livre`, com título, mensagem e tipo de app (inclui WhatsApp, Telegram e Instagram). Configuração manual de uma automação de notificação recebida do iOS 27. App não intercepta nem responde mensagens por conta própria.
- Protocolo Health experimental: negociação de capacidade, solicitação de dados, recepção de chunks e leitura de intervalos de passos, distância, calorias, amostras de frequência cardíaca, SpO2 e estágios de sono. Só importa valores estruturados e validados, sem inferir medições, sem inventar estágios de sono e sem importar totais cumulativos como incrementos.
- HealthKit com autorização explícita, arquivo local protegido, identificação estável por dispositivo + tipo + tempo e versão de sincronização. Pacotes não interpretados são arquivados localmente (até 32 MB) sem lançar dados não compreendidos. Não há servidores nem rastreamento. O aplicativo não modifica firmware. O aplicativo pode consumir mais bateria se o áudio silencioso de chamada for ativado.

## Como compilar usando Windows (GitHub Actions)

1. Extraia o ZIP em uma pasta do Windows. Instale Git e GitHub CLI (se necessário, execute `winget install --id Git.Git -e` e `winget install --id GitHub.cli -e`). Feche e abra novamente o terminal após instalar.
2. Tenha uma conta GitHub. Abra a pasta que contém este README no PowerShell. Execute `gh auth login --hostname github.com --git-protocol https --web --scopes workflow` e conclua a autorização no navegador. Não compartilhe sua senha ou token com terceiros.
3. Execute `powershell -NoProfile -ExecutionPolicy Bypass -File .\Compilar-Windows.ps1`. A opção vale apenas para o processo desta execução. Revise a confirmação: o script cria um novo repositório **privado** na sua conta e envia o código-fonte GPL deste pacote. Ele não envia dados pessoais de saúde. GitHub Actions no macOS usa a cota da conta; confirme que seu plano tem minutos disponíveis e que não há cobrança habilitada se quiser custo zero. O código também pode ser colocado manualmente em um repositório GitHub vazio, na branch `main`.
4. Aguarde. O workflow executa testes Swift e JavaScript, gera o projeto Xcode, compila para iPhone, insere a declaração HealthKit e tenta produzir `Fit3Livre.ipa`. Se falhar, abra a aba **Actions** no GitHub, selecione a execução e compartilhe a mensagem de erro (não credenciais). O script baixa o artefato para `saida` quando a compilação termina com sucesso.
5. A assinatura ad hoc incluída no IPA não é suficiente para executar no dispositivo. O SideStore deve assiná-lo com a conta Apple pessoal e provisionar o HealthKit. O funcionamento dessa etapa ainda não foi testado com este IPA; se necessário, revisar a assinatura e o perfil antes de prosseguir.

## Instalar no iPhone

Documentação oficial do SideStore: https://docs.sidestore.io/docs/installation/install.html

Instale o SideStore pelo Windows seguindo o guia atualizado do projeto. Conecte seu iPhone por USB, autorize o computador, conclua o provisionamento solicitado. Não instale certificados de terceiros desconhecidos. Importe o IPA produzido por você em SideStore → My Apps → +. Se necessário, ative Modo Desenvolvedor seguindo o guia do SideStore. Atualize o certificado a cada 7 dias (Refresh All); a renovação automática depende do iOS e das condições do SideStore. Não apague o app para renovar, pois os dados locais seriam apagados.

## Teste no relógio (na ordem)

1. Desative o Bluetooth de qualquer Android que esteja conectado à Fit3. Se a pulseira já estava pareada, só redefina o dispositivo após considerar que a redefinição apaga os dados armazenados. Abra o app e selecione a Galaxy Fit3; aceite o pareamento no iPhone, se solicitado. Verifique horário e bateria.
2. Envie a notificação de teste do app. Depois abra Atalhos → Automação → notificação recebida → escolha WhatsApp → executar imediatamente. Adicione `Enviar à Fit3 Livre`. Mapeie o título e o conteúdo da entrada de notificação para os respectivos parâmetros; selecione WhatsApp. Deixe o app em segundo plano; não o force a fechar. Teste com mensagem de outra pessoa. A prévia do conteúdo precisa estar disponível ao Atalhos; a exibição de prévias na tela bloqueada é uma escolha de privacidade. Os rótulos exatos da automação podem variar no iOS 27.
3. Habilite o botão `Autorizar integração com Saúde`, conceda somente as permissões desejadas, pressione `Sincronizar dados da Fit3`. Confira amostras e horários no Saúde → Buscar → categoria → Mostrar todos os dados. Teste passos, frequência, depois SpO2 e sono. Compare com os valores da pulseira, inclusive ao sincronizar duas vezes. Pare o uso caso apareçam valores incorretos. A prioridade das fontes no Saúde pode afetar o total exibido quando iPhone e pulseira registram passos em paralelo.
4. Se a importação não funcionar, anote o status do app/entitlements e o modelo de firmware; o log protocolar não contém textos das mensagens ou conteúdo de pacotes de saúde. Não compartilhe arquivos `packets` de saúde sem consentimento.

## Limitações da versão 0.1

A porta Swift e o HealthKit ainda não passaram por compilação nativa nem teste físico. O fluxo de WhatsApp ainda exige conferir os campos oferecidos pelo iOS 27 na automação real. O parser só entende os tipos de registros documentados; não exporta exercícios completos, andares, ou sono agregado sem estágios exatos. Medições não importadas ficam locais. A exibição de ícones oficiais de apps não é garantida. A instalação de novos mostradores e resposta às mensagens não foram implementadas. Nenhum certificado, senha ou conta paga é fornecido. Os testes JS não comprovam que o app Swift compila ou funciona com hardware real.

## Licença e fontes

GPL-3.0-only, consulte `LICENSE`. Trabalho derivado de [GokulArumugam/Fit3Bridge](https://github.com/GokulArumugam/Fit3Bridge) e de [yuriyurin/Fit3-App](https://github.com/yuriyurin/Fit3-App) (GPL-3.0-only). Os documentos originais estão em `docs/`; as instruções desta versão prevalecem sobre links e IDs do autor original. Alterações: HealthCodec, HealthBridge, automações WhatsApp, interface em português, build privado e proteção de logs. O decodificador em JS serve apenas para testes locais de diagnóstico.
Referências: https://developer.apple.com/videos/play/wwdc2026/310/ e https://developer.apple.com/documentation/healthkit/.
