# Exame Saúde

App Android + iOS (Flutter, uma base, canais nativos) para importar
resultados de exame de laboratório para o app de saúde do celular.

## Fluxo
1. Você escolhe o **PDF do laudo** no aparelho.
2. O app extrai o texto do PDF **no aparelho, sem rede** e separa os
   resultados conhecidos (hemograma, hemoglobina glicada, ureia/creatinina,
   ácido úrico, TGO/TGP, colesterol total/HDL/LDL, triglicerídeos,
   T4 livre, TSH, CPK, urina básica).
3. Você **revisa**: desmarca o que não quiser, corrige valor se o PDF
   tiver quebrado algum número.
4. Você toca em **Importar** e aprova a permissão na tela do sistema.

O app não faz diagnóstico. Ele só separa e grava o que você revisar.

## Android — Health Connect
Grava o painel como **registros médicos FHIR** (Observation de
laboratório) no Health Connect, com a permissão `WRITE_MEDICAL_DATA`.

Limites honestos:
- A API de registros médicos é **experimental**
  (`ExperimentalPersonalHealthRecordApi`, `connect-client 1.1.0-beta02`),
  exige compilar com o SDK do **Android 16** e pode mudar.
- Depende do aparelho suportar `FEATURE_PERSONAL_HEALTH_RECORD`.
  Se não suportar, o app avisa e **não grava nada**.
- Sem permissão de internet no manifesto.

## iOS — HealthKit
**O HealthKit não aceita gravar laudo completo por app de terceiros.**
Registros clínicos no app Saúde são somente leitura, vindos de
provedores de saúde; não há API pública de escrita para painel de
laboratório.

Então, no iOS, o app:
- grava apenas tipos graváveis que façam sentido, hoje **glicemia**
  somente se houver glicose de verdade no laudo — **HbA1c nunca vira
  glicose**, são medidas diferentes;
- deixa o painel completo pronto em **FHIR JSON** para exportar/
  compartilhar como arquivo.

## Privacidade
- Tudo no aparelho: sem rede, sem conta, sem analytics.
- O PDF não sai do celular; só os resultados que você revisar e
  aprovar são gravados no app de saúde.
- Este repositório não contém dado pessoal nem exame real; os testes
  usam texto sintético anonimizado.

## Como compilar
Pré-requisitos: Flutter estável, Android Studio/SDK Android 16 para
Android; Mac com Xcode e conta de desenvolvedor Apple para iOS
(capability HealthKit ativada no Xcode e no `Runner.entitlements`).

```bash
flutter pub get
flutter test
flutter run            # aparelho conectado
flutter build apk      # Android
flutter build ios      # iOS (no Mac)
```

Atenção à licença do `syncfusion_flutter_pdf` antes de publicar;
para uso pessoal, confira os termos vigentes.

## Estado honesto
Projeto montado para revisão, com estrutura mínima completa do app e dos
canais nativos. Faltam os arquivos gerados pelo Flutter (Gradle wrapper,
projeto Xcode/Podfile, temas e ícones): gere com `flutter create` numa
cópia e reaplique `lib/`, `test/` e as alterações de `android/` e `ios/`,
ou complete a estrutura na primeira compilação.
**Não foi compilado nem testado em aparelho neste ambiente** (sem Flutter/Dart/Java/Xcode aqui); a lógica
do parser foi validada por um teste equivalente em Python com o mesmo
texto sintético do teste Dart. Antes de usar de verdade: compilar,
rodar `flutter test`, importar um laudo de teste e conferir no app
de saúde o que entrou.

## E gravar no app do Google no iOS para ele repassar ao Saúde da Apple?
Não resolve o laudo. O Health Connect é só do Android; no iPhone, o app do Google
(Google Health, antigo Fitbit) conversa com o HealthKit apenas nos tipos que a Apple
deixa qualquer app gravar (atividade, sono, frequência cardíaca etc.). Resultado de
laboratório não tem tipo gravável no HealthKit e registro clínico é somente leitura
de provedores — essa restrição vale para o Google também, então a ponte não cria uma
permissão nova. Por isso o app iOS grava direto os tipos permitidos e exporta o
painel completo em FHIR JSON.
