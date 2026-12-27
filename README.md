# ABAP File Upload — Price List Dry-Run (MM)

Upload de arquivo de lista de preços de compra com **validação completa antes de qualquer gravação**: parser com contrato explícito, validação semântica entre linhas (duplicidade e sobreposição de vigência), relatório de erros por linha e gate tudo-ou-nada. O relatório é **dry-run**: lê, valida, mostra — e não escreve nada em tabela nenhuma.

Projeto da trilha SAP ABAP — degrau **upload/arquivo**, depois da base clássica e de CDS (ALV/Open SQL, seleção validada, tabelas internas, OO, ABAP Unit, CDS). SAP em formação, engenharia sênior: a bagagem de quem já fez ingestão de arquivo idempotente em Python aplicada ao vocabulário ABAP (`GUI_UPLOAD`, `OPEN DATASET`, ALV), sem se vender como experiente em SAP.

## A pergunta que ele responde

> Este arquivo de preços pode ser gravado inteiro, sem ambiguidade — e se não pode, exatamente quais linhas, quais campos e por quê?

## Contrato do arquivo (enforçado, nunca adivinhado)

```
MATNR;WERKS;LIFNR;NETPR;WAERS;DATAB;DATBI;MEINS
MAT-100;1000;FORN01;10,50;BRL;20270101;20271231;UN
MAT-100;1000;FORN01;11,00;BRL;20280101;20281231;UN
```

- Separador `;` porque o decimal é **vírgula pt-BR** (`1.234,56`). Preço em formato ambíguo (`1234.56`) é **recusado**, não lido como `123456` — dinheiro ambíguo não se adivinha.
- Header errado = arquivo recusado inteiro. Parsear sob layout chutado é como preço errado chega ao banco.
- Datas `YYYYMMDD` de calendário real (29/02 só em ano bissexto), período não invertido, códigos trimados e em maiúsculas, teto de 10.000 linhas de dados.
- Exemplos prontos em `examples/price-list-valid.csv` e `examples/price-list-invalid.csv` (o inválido exercita sobreposição + cinco erros sintáticos numa linha).

## Camadas

| Classe | Papel |
|---|---|
| `ZCL_MM_UPLOAD_FILE_READER` | Único ponto que toca o mundo externo. Frontend via `GUI_UPLOAD` (`CL_GUI_FRONTEND_SERVICES`, só diálogo) ou servidor via `OPEN DATASET` (única opção em background); os dois devolvem o mesmo `string_table` |
| `ZCL_MM_PRICE_UPLOAD_PARSER` | Camada sintática pura: linhas cruas → linhas tipadas + **todos os erros de todas as linhas** (linha/campo/código/mensagem). Linha só entra no resultado se estiver 100% limpa |
| `ZCL_MM_PRICE_UPLOAD_VALIDATOR` | Camada semântica pura: regras **entre** linhas. Ordena por material/centro/fornecedor/vigência e faz uma passagem — `DUPLICATE_KEY`, `PERIOD_OVERLAP`; períodos adjacentes (troca de preço no tempo) são válidos |
| `ZCL_MM_PRICE_UPLOAD_SERVICE` | Gate tudo-ou-nada: `is_ready` só com ≥1 linha e **zero** erros das duas camadas. É o contrato que o passo de gravação (BAPI, próximo degrau) terá de checar |
| `ZMM_PRICE_UPLOAD` | Relatório fino: tela de seleção com F4 de arquivo, checkbox frontend/servidor, ALV de linhas válidas ou de erros. Nenhuma regra mora nele |
| `ZCX_MM_UPLOAD_INVALID` | Exceção só para falha de arquivo (ilegível, caminho vazio). Erro de linha é **dado**, coletado — não exceção |

## Conceitos demonstrados

- **Validar tudo antes de gravar qualquer coisa** — o mesmo princípio de ingestão transacional em Python: arquivo parcialmente ruim não gera gravação parcial, gera relatório completo de erros numa passada só
- **Erro de linha como dado, erro de arquivo como exceção** — quem corrige planilha precisa da lista inteira, não de um erro por tentativa
- **Sobreposição de vigência** detectada em memória com sort + uma passagem (mantendo o período mais largo da chave como referência), o equivalente ao que uma exclusion constraint faria no banco
- **Frontend × servidor** sem vazar para a regra: `GUI_UPLOAD` não existe em background, `OPEN DATASET` não lê o PC do usuário — a escolha mora no leitor, parser/validador nem sabem a origem
- **Contrato de formato explícito**: header, separador, decimal, datas e teto de linhas documentados e enforçados; reexecutar o dry-run é idempotente por construção (não lê nem escreve estado)

## Estrutura

```
src/
  zcl_mm_upload_file_reader.clas.abap        " GUI_UPLOAD / OPEN DATASET
  zcl_mm_price_upload_parser.clas.abap       " sintaxe + erros por linha
  zcl_mm_price_upload_parser.clas.testclasses.abap     " 15 testes
  zcl_mm_price_upload_validator.clas.abap    " duplicidade/sobreposição
  zcl_mm_price_upload_validator.clas.testclasses.abap  " 8 + 5 testes (gate)
  zcl_mm_price_upload_service.clas.abap      " gate tudo-ou-nada
  zcx_mm_upload_invalid.clas.abap            " exceção de arquivo
  zmm_price_upload.prog.abap                 " relatório fino + ALV
examples/                                    " CSV válido e inválido
EXPLICACAO.md                                " conceito a conceito, SQL/Python
CHANGELOG.md
abaplint.json                                " lint estático
.github/workflows/abaplint.yml               " CI: abaplint a cada push/PR
```

Nomes de arquivo no padrão abapGit, prontos para importar num sistema de prática.

## Validação — e o limite dela, dito plainamente

- Lint estático com [abaplint](https://abaplint.org): **0 issues** (local e na CI), sintaxe ABAP 7.54.
- **Nada foi ativado nem executado num sistema SAP** (produtivo nem de prática): não há sistema ligado neste ambiente. CI verde aqui significa ABAP bem-formado e parseável, **não** upload rodado nem teste verde. Os 28 testes ABAP Unit também não rodaram.
- Com um sistema de prática: importar via abapGit, ativar as classes, rodar `ZMM_PRICE_UPLOAD` com os CSVs de `examples/` e rodar os testes.

## Limitações conhecidas

- **Não grava nada, de propósito.** Gravação via BAPI com `BAPIRET2`/COMMIT explícito é o próximo degrau da trilha; este projeto entrega o gate (`is_ready`) que aquela gravação terá de respeitar.
- **Sem checagem contra dados já no SAP** (material/fornecedor/centro existem? moeda/unidade no customizing?): isso exige `SELECT` em sistema real. O validador é puro de propósito; a checagem referencial entra como camada separada quando houver sistema — declarado aqui em vez de fingido.
- CSV simples sem aspas/escape: campo com `;` dentro não é suportado (códigos e números do contrato não contêm `;`). Arquivo Excel `.xlsx` de verdade pediria outra leitura — fora do escopo.
- Encoding do frontend depende do codepage da GUI (`GUI_UPLOAD` ASC); no servidor, UTF-8 explícito no `OPEN DATASET`.

> Honestidade de escopo: projeto de estudo da trilha SAP ABAP, de quem está estudando SAP ABAP/CDS/RAP (em formação, ainda sem trabalho em SAP) com experiência prévia longa em backend Python, banco de dados e DevOps/Cloud. Não executado em sistema SAP produtivo nem de prática.
