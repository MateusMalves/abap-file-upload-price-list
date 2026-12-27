# Changelog

## 0.1.0 — 2026-12-27

- Degrau upload/arquivo da trilha SAP ABAP: dry-run de lista de preços de compra a partir de arquivo CSV (`;`, decimal pt-BR), sem gravar nada.
- Parser puro `ZCL_MM_PRICE_UPLOAD_PARSER` (contrato de header, preço pt-BR sem ambiguidade, datas de calendário reais, todos os erros de todas as linhas), validador semântico `ZCL_MM_PRICE_UPLOAD_VALIDATOR` (duplicidade e sobreposição de vigência por material/centro/fornecedor), gate tudo-ou-nada `ZCL_MM_PRICE_UPLOAD_SERVICE` (`is_ready` só com zero erros), leitor `ZCL_MM_UPLOAD_FILE_READER` (frontend via `GUI_UPLOAD` e servidor via `OPEN DATASET`), relatório fino `ZMM_PRICE_UPLOAD` com F4 e ALV de linhas/erros.
- 28 testes ABAP Unit (parser, validador, gate) e arquivos de exemplo válido/inválido.
- abaplint 0 issues local e na CI; nada ativado/executado em sistema SAP (sem sistema de prática ligado).
