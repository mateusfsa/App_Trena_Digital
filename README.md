# Trena Digital

App Flutter para o caso de uso **Registrar Medição com Foto e Trena Bluetooth**.
Um profissional de campo fotografa o local, indica a dimensão na foto e
associa a ela o valor medido por uma trena laser Bluetooth (ex.: Leica DISTO,
Bosch GLM) — ou, na ausência dela, digita o valor manualmente.

## Como rodar

Os arquivos de plataforma mínimos (`AndroidManifest.xml`, `Info.plist`) já estão
incluídos com as permissões necessárias. Para gerar o restante do scaffolding
nativo (MainActivity, Gradle, Runner.xcodeproj) sem sobrescrever esses arquivos:

```bash
flutter create .
flutter pub get
flutter run
```

Requer um **dispositivo físico** (a câmera e o Bluetooth não funcionam no
emulador).

## Estrutura

```
lib/
  main.dart                         # bootstrap, câmeras, providers
  models/
    project.dart                    # projeto (pré-condição: projeto aberto)
    annotation.dart                 # linha indicada na foto (coords normalizadas)
    measurement.dart                # valor + unidade + origem + rastreabilidade
    measurement_record.dart         # foto + medições + metadata (pós-condição)
    calibration.dart                # calibração do ScaleEngine (FOV / objeto de referência)
  services/
    auth_service.dart               # autenticação (mock) -> usuário p/ metadata
    database_service.dart           # persistência local (sqflite)
    bluetooth_measure_service.dart  # scan/conexão/parse da trena (BLE)
    trena_parsers.dart              # estratégias de decodificação do frame BLE
    export_service.dart             # exportação PDF (com fotos) e CSV
    scale_engine.dart               # matemática do modo "medição por escala"
    calibration_service.dart        # persistência da calibração
  providers/
    project_provider.dart           # projeto aberto + registros (CRUD)
  widgets/
    annotation_painter.dart         # desenha as linhas/valores sobre a foto
    magnifier_loupe.dart            # lupa de precisão ao marcar pontos na foto
  screens/
    login_screen.dart               # entrar
    projects_screen.dart            # lista/cria/abre projeto
    project_detail_screen.dart      # passo 1 + orquestra o fluxo + exportar
    record_detail_screen.dart       # ver/editar/excluir/remedir/exportar
    capture/
      bluetooth_connect_sheet.dart  # passo 2 (+ fallback manual)
      camera_screen.dart            # passo 3
      annotate_screen.dart          # passos 4..7 + múltiplas medições + edição
      trena_diagnostic_screen.dart  # modo diagnóstico (serviços/characteristics/frames)
    scale/
      scale_measure_screen.dart     # fluxo do modo "medição por escala"
      object_type_sheet.dart        # seleção do tipo de objeto (Parede/Porta/Janela/Objeto)
```

## Exportação e edição

**Exportar** (menu na tela do projeto, ou no detalhe de um registro):

- **PDF** — laudo com a foto, as linhas indicadas desenhadas sobre ela, tabela
  de dimensões/valores e metadata. Abre o diálogo nativo de compartilhar/imprimir
  (`printing`).
- **Planilha (CSV)** — uma linha por medição (projeto, data, dimensão, valor,
  unidade, origem, trena, usuário). Delimitador `;`, decimal com vírgula e BOM
  UTF-8 → abre direto no Excel pt-BR. Compartilhado via `share_plus`.

**Editar** (toque em um registro → `RecordDetailScreen`):

- Editar rótulo, valor e unidade de cada medição.
- Excluir medições individuais ou o registro inteiro (foto + medições).
- **Remedir**: reabre a foto (`AnnotateScreen` em modo edição) para desenhar e
  medir novas dimensões — com a trena ou manualmente — preservando id, foto e
  data de criação do registro.

## Mapeamento do caso de uso

| Caso de uso | Implementação |
|---|---|
| Pré: autenticado, projeto aberto | `LoginScreen` → `ProjectsScreen.openProject` |
| 1. Iniciar Medição | Botão "Adicionar Medição com Foto" em `ProjectDetailScreen` |
| 2. Conectar Trena | `BluetoothConnectSheet` (scan + connect via `flutter_blue_plus`) |
| 3. Capturar Foto | `CameraScreen` (`camera`) |
| 4. Identificar dimensão | Arrastar sobre a foto → `Annotation` (coords normalizadas) |
| 5. Realizar Medição | Instrução exibida ao tocar "Medir dimensão" |
| 6. Receber e Associar | Stream `readings` da trena → `_commit` liga valor à anotação |
| 7. Salvar e Finalizar | `MeasurementRecord` (foto+valor+indicação+metadata) em sqflite |
| Alt: Falha na Conexão | Erro no sheet → "tentar novamente" ou "inserir manualmente" |
| Alt: Múltiplas Medições | Desenhar nova linha e medir; lista acumula na mesma foto |
| Alt: Inserção Manual | `manualMode` → diálogo de valor; marcado `MeasurementSource.manual` |

## Medição por escala (foto + distância focal)

Segundo modo de medição, baseado em fotogrametria: a trena fornece **uma**
distância D ao plano e as dimensões são calculadas a partir dos **pixels** da
foto. Acesse pelo botão "Adicionar Medição com Foto" → "Medição por escala".

Fluxo: escolher tipo (Parede/Porta/Janela/Objeto) → conectar trena → foto →
ler D → marcar Largura e Altura na foto → o app calcula Largura, Altura e Área
→ ajustes (reler D / repetir marcação) → salvar.

Matemática (modelo pinhole), em `lib/services/scale_engine.dart`:

```
tamanho_real (m) = pixels * D / f_pixels
f_pixels = focal_equivalente_35mm * largura_imagem_px / 36
área (m²)  = área_px * (D / f_pixels)²
```

A distância focal vem do EXIF da foto (`FocalLengthIn35mmFilm`) quando
disponível; senão o app pede a focal equivalente a 35 mm (ex.: 26 mm). O
`ScaleEngine` também suporta calibração por FOV e por objeto de referência.

**Limitações / pressupostos** (afetam a precisão):

- O plano medido deve estar **perpendicular** à câmera e à distância D.
- Pixels quadrados e distorção de lente desprezível.
- A focal equivalente a 35 mm informada/EXIF deve corresponder à lente usada.
- Para desnível, o ideal é usar o modo 2-pontos (Pitagóricas) da trena — ainda
  não implementado; ver "Pendências".

## Protocolo da trena (multi-estratégia + diagnóstico)

A Mileseey M120-B usa um protocolo BLE **aberto** (confirmado pela lista de
dispositivos do ImageMeter: LE, detecção automática, transmite comprimento +
unidade) — diferente dos modelos Tuya/criptografados (D9 Pro, DP20 Pro, D5),
que são incompatíveis. Mas os UUIDs e o layout de bytes exatos não são
publicados.

Por isso a abordagem não depende de UUID de fabricante:

- `bluetooth_measure_service.dart` assina **todas** as características de
  notificação do aparelho.
- `trena_parsers.dart` decodifica cada frame com várias estratégias —
  `float32` LE/BE (Leica), texto **ASCII** decimal, e inteiro de **milímetros**
  (uint16/uint32 LE/BE) — e escolhe a leitura plausível (0,03–500 m).

### Como finalizar o formato exato da M120-B

Há um **modo diagnóstico** (ícone de Bluetooth na tela do projeto → conectar →
"Diagnóstico da trena"). Ele lista serviços/características e mostra cada frame
bruto em hex com todas as interpretações possíveis. Procedimento:

1. Conecte a M120-B e abra o diagnóstico.
2. Aponte e pressione "medir" no aparelho 3–4 vezes com distâncias conhecidas
   (ex.: 1,000 m, 2,000 m).
3. Toque em "Copiar log" e me envie. Com isso eu travo o parser exato (UUID +
   offset + formato) da M120-B.

Na prática, o parser multi-estratégia já costuma ler ASCII/float/mm
automaticamente; o diagnóstico serve para garantir 100% de precisão e descartar
pacotes de status.

## Pendências

- Confirmar o frame exato da **Mileseey M120-B** via captura de diagnóstico.
- Botões que **enviam comando** "Ler distância" / "Ler 2 pontos (Pitagóricas)"
  para a trena, e o modo Pitagórico para desnível.
- Área por polígono na UI (o `ScaleEngine` já calcula; a tela usa Largura×Altura).

## Regras de negócio

- **Precisão**: o valor BLE é guardado como `double` (sem arredondar) e exibido
  com a precisão do dispositivo. Ver `_parsePayload` e `Measurement.value`.
- **Integridade**: o valor numérico só existe acoplado à sua `Annotation` dentro
  de `Measurement` — não há valor "solto" sem indicação visual.
- **Rastreabilidade**: cada medição guarda `deviceModel`, `createdAt` e o
  `userId`; o registro guarda projeto, foto e timestamp.
