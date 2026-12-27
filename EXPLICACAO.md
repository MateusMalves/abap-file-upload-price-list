# EXPLICACAO — Upload/arquivo (degrau 6): dry-run de lista de preços

Roteiro para replicar sozinho, conceito a conceito, ancorado no Python/SQL que você já domina. Ordem de leitura = ordem de criação: contrato do arquivo → parser → validador → gate → leitor → relatório. Sem sistema SAP ligado, a replicação aqui é ler/escrever o ABAP e conferir com abaplint; rodar o upload fica para quando houver sistema de prática.

## 1. O mapa mental: é o seu ingest de Python, com outros nomes

Em Python você escreveria:

```python
rows, errors = parse_price_file(lines)      # sintaxe, erro por linha
errors += validate_periods(rows)            # semântica entre linhas
if errors:
    report(errors)                          # nada gravado
else:
    write_all(rows)                         # só com o arquivo inteiro limpo
```

Este projeto é **exatamente esse desenho**, parando antes do `write_all` (gravar via BAPI é o próximo degrau). O que muda é o vocabulário: `GUI_UPLOAD`/`OPEN DATASET` no lugar de `open()`, tabela interna no lugar de `list[dataclass]`, ALV no lugar de imprimir o relatório. Se você entende o desenho em Python, já entende o projeto; o resto é sintaxe.

## 2. O contrato do arquivo vem primeiro — e é enforçado

```
MATNR;WERKS;LIFNR;NETPR;WAERS;DATAB;DATBI;MEINS
MAT-100;1000;FORN01;1.234,56;BRL;20270101;20271231;UN
```

Três decisões para saber defender:

- **Separador `;` porque o decimal é vírgula.** CSV brasileiro usa `;` justamente para a vírgula ser o decimal. Se o separador fosse `,`, o preço `10,50` viraria dois campos.
- **Preço ambíguo é recusado, nunca adivinhado.** `1234.56` (ponto decimal) sob contrato pt-BR poderia ser mil duzentos e trinta e quatro e cinquenta e seis — ou cento e vinte e três mil quatrocentos e cinquenta e seis sem centavos. O parser aceita só `1234`, `1234,5`, `1.234,56` (regex) e devolve `PRICE_FORMAT` para o resto. Em Python é o mesmo instinto de não fazer `float(s.replace(',', '.'))` cego em dinheiro.
- **Header errado recusa o arquivo inteiro.** Se o header não é o contrato, você não sabe o que cada coluna significa; parsear "no chute" é como preço de um material vai parar em outro. Um erro de arquivo, zero linhas — igual validar o schema antes do `csv.DictReader` processar qualquer linha.

## 3. Parser: erro de linha é dado, não exceção

`ZCL_MM_PRICE_UPLOAD_PARSER->parse` recebe `string_table` (as linhas cruas) e devolve linhas tipadas + erros. Pontos centrais:

- **Coleta todos os erros de todas as linhas.** Planta errada + moeda errada + unidade errada na mesma linha = três erros de uma vez. Quem corrige planilha quer a lista completa numa passada, não um erro por tentativa de upload. É o `errors.append(...)` em loop do Python, não `raise` no primeiro problema.
- **Linha só entra no resultado se estiver 100% limpa.** O parser guarda `lv_errors_before` e só faz `APPEND` se a contagem de erros não mudou naquela linha. Linha meio-válida não existe no resultado — igual só adicionar à lista de válidos depois de todas as checagens do `for`.
- **Cada erro carrega linha, campo, código e mensagem.** `line_no` é o número real no arquivo (header = 1), então a pessoa abre a planilha e vai direto à linha. Código (`PRICE_FORMAT`, `PERIOD_INVERTED`) é para máquina/teste; mensagem é para humano.
- **Data de calendário de verdade.** `20270229` tem 8 dígitos e formato certo, mas 2027 não é bissexto. O parser checa mês/dia com regra de ano bissexto — o equivalente a `datetime.strptime` rejeitar, em vez de só regex de formato. Em ABAP, campo `TYPE d` aceita lixo se você só atribuir; a validação tem de ser sua.
- **Normalização na borda:** `condense` (trim + colapsa espaços) e `to_upper` nos códigos, uma vez, no parser. Daí para frente, `MAT-100` é sempre `MAT-100` — ninguém compara `' mat-100 '` com `'MAT-100'` no validador.

Exceção (`ZCX_MM_UPLOAD_INVALID`) fica só para falha de **arquivo**: caminho vazio, arquivo ilegível. Misturar os dois níveis — exceção para erro de linha — obrigaria quem chama a tratar fluxo normal de correção como falha excepcional.

## 4. Validador: a regra que só existe entre linhas

Uma linha sozinha pode estar perfeita e ainda estar errada: outra linha já precifica o mesmo material/centro/fornecedor no mesmo período. Isso é regra **entre** linhas, por isso classe separada e pura (sem `SELECT`):

```abap
SORT lt_sorted BY material plant supplier valid_from valid_to.
" uma passagem comparando com a referência da mesma chave:
"   mesmo período        -> DUPLICATE_KEY
"   período sobreposto   -> PERIOD_OVERLAP
"   período adjacente    -> ok (troca de preço no tempo)
```

- É o algoritmo que no banco seria uma **exclusion constraint** (Postgres: `EXCLUDE USING gist (key WITH =, period WITH &&)`). Aqui o arquivo ainda não é tabela, então a checagem é em memória: sort + uma passagem, O(n log n) — o mesmo que você faria com `sorted(rows)` + comparação com o anterior em Python.
- **Detalhe que separa do ingênuo:** a referência não é simplesmente "a linha anterior". Um período longo (2027–2028) sobrepõe uma linha de 2028 que não sobrepõe a vizinha imediata dela. Por isso o código mantém como referência a linha de **maior `valid_to`** já vista para a chave. Tem teste só para isso (`long_period_overlaps_later`).
- **Adjacente não é sobreposição:** vigência até 31/12/2027 e próxima a partir de 01/01/2028 é troca de preço normal. A comparação é `valid_from <= referencia-valid_to` → sobrepõe; começar no dia seguinte passa.
- O que o validador **não** faz, de propósito: checar se material/fornecedor existem no SAP. Isso é `SELECT` em sistema real — camada separada quando houver sistema, declarada no README em vez de fingida com tabela mockada.

## 5. O gate: tudo ou nada, num boolean só

`ZCL_MM_PRICE_UPLOAD_SERVICE->run` junta as camadas:

1. parse, coletando erros sintáticos por linha;
2. valida a semântica sobre as linhas limpas **mesmo se** outras linhas falharam no parse — quem corrige o arquivo recebe sintaxe e sobreposição num relatório só, não uma camada por tentativa (só pula se não há linha limpa nenhuma, caso em que o parser já disse o porquê);
3. `is_ready = erros vazios E pelo menos uma linha`.

Esse boolean é o contrato com o futuro passo de gravação: quem grava (BAPI, próximo degrau) checa `is_ready` e só então escreve — arquivo parcialmente ruim nunca vira gravação parcial. É o `if errors: abort` antes do `session.commit()` no seu ingest. E reexecutar o dry-run é idempotente por construção: ele não lê nem escreve estado nenhum, então rodar dez vezes dá o mesmo resultado — a propriedade que você quer antes de qualquer escrita de verdade.

## 6. Leitor: frontend × servidor, sem vazar para a regra

SAP tem dois mundos de arquivo, e confundi-los é erro clássico de quem começa:

- **Frontend** (`GUI_UPLOAD` via `CL_GUI_FRONTEND_SERVICES`): lê o arquivo no **PC do usuário**. Só existe com GUI/dialog; job em background não tem frontend — `no_batch`/`error_no_gui` são exceções reais desse método, tratadas com `sy-subrc` + `TRY/CATCH`.
- **Servidor** (`OPEN DATASET ... IN TEXT MODE ENCODING UTF-8`): lê o arquivo no **servidor de aplicação**. É a única opção em background, e o caminho é do servidor, não do PC — apontar para `C:\...` aqui não acha nada.

Os dois devolvem o mesmo `string_table`, então parser/validador/serviço não sabem a origem. É o port/adapter dos seus projetos Python: a regra depende de "linhas", não de "arquivo do PC". No relatório, o checkbox `p_srv` escolhe a fonte e o F4 (`file_open_dialog`) só faz sentido para frontend.

## 7. Relatório fino e testes

`ZMM_PRICE_UPLOAD` só faz: tela de seleção → leitor → serviço → ALV (linhas válidas se `is_ready`, erros caso contrário) + mensagem dizendo explicitamente "nothing written". Nenhuma regra nele — regra em relatório é regra que teste nenhum alcança.

Os 28 testes ABAP Unit cobrem as três classes puras: contrato de preço/data/header, coleta de múltiplos erros, linha ruim não bloqueando a boa no parser (mas bloqueando o gate), adjacência × sobreposição × duplicidade, período longo, chave diferente sem conflito, e o tudo-ou-nada. Leitor e relatório não têm teste unitário porque dependem de GUI/servidor — fingir teste ali seria teatro; a lógica testável foi empurrada para as classes puras justamente para isso.

## 8. Como replicar sozinho

1. Escreva o contrato do arquivo (header, separador, decimal, datas, teto) antes de qualquer código.
2. Parser puro: linhas cruas → tipadas + erros coletados; header errado recusa tudo.
3. Validador puro: sort pela chave + vigência, uma passagem com referência de maior `valid_to`.
4. Gate: `is_ready` só com zero erros e ≥1 linha; semântica sobre as linhas limpas mesmo com erro sintático em outras.
5. Leitor com os dois mundos (frontend/servidor) devolvendo o mesmo tipo.
6. Relatório fino com F4 + ALV; mensagem explícita de que nada foi gravado.
7. Testes das classes puras primeiro nas fronteiras: preço ambíguo, 29/02, período adjacente × sobreposto, uma linha ruim bloqueando o todo.
8. `abaplint` até 0 issues; README dizendo o que não rodou e o que ficou de fora (gravação e checagem referencial).

Pergunta de entrevista que este degrau prepara: *"como você faz upload de arquivo em ABAP?"* — resposta forte não é "GUI_UPLOAD e MODIFY na tabela": é contrato de formato, validação completa com erro por linha, tudo-ou-nada antes de gravar, frontend × background, e gravação depois via BAPI atrás do gate.
