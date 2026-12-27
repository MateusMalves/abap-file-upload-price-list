*&---------------------------------------------------------------------*
*& Class ZCL_MM_PRICE_UPLOAD_SERVICE
*&---------------------------------------------------------------------*
*& All-or-nothing gate over parser + validator.
*&
*& is_ready is true only when the file has at least one data
*& line and ZERO errors from both layers. That single boolean
*& is the contract a future write step (BAPI, next step of the
*& ladder) must check before persisting anything: validate
*& everything first, write nothing on a partially bad file.
*& Re-running the same file through this gate is idempotent by
*& construction - it reads nothing and writes nothing.
*&---------------------------------------------------------------------*
CLASS zcl_mm_price_upload_service DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    TYPES: BEGIN OF ty_outcome,
             lines       TYPE zcl_mm_price_upload_parser=>ty_lines,
             errors      TYPE zcl_mm_price_upload_parser=>ty_errors,
             is_ready    TYPE abap_bool,
             valid_count TYPE i,
             error_count TYPE i,
           END OF ty_outcome.

    METHODS run
      IMPORTING
        it_raw            TYPE string_table
      RETURNING
        VALUE(rs_outcome) TYPE ty_outcome.

ENDCLASS.


CLASS zcl_mm_price_upload_service IMPLEMENTATION.

  METHOD run.
    DATA(ls_parsed) = NEW zcl_mm_price_upload_parser( )->parse( it_raw ).
    rs_outcome-lines  = ls_parsed-lines.
    rs_outcome-errors = ls_parsed-errors.

    " Semantic checks run over the clean lines even when other
    " lines failed parsing: whoever fixes the file gets syntax
    " and overlap errors in one report, not one layer per attempt.
    " Skipped only when there is no clean line at all (empty or
    " header-only file), where the parser already said why.
    IF rs_outcome-lines IS NOT INITIAL.
      DATA(lo_validator) = NEW zcl_mm_price_upload_validator( ).
      DATA(lt_semantic) = lo_validator->validate( rs_outcome-lines ).
      APPEND LINES OF lt_semantic TO rs_outcome-errors.
    ENDIF.

    SORT rs_outcome-errors BY line_no field code.
    rs_outcome-valid_count = lines( rs_outcome-lines ).
    rs_outcome-error_count = lines( rs_outcome-errors ).
    rs_outcome-is_ready = xsdbool(
      rs_outcome-errors IS INITIAL
      AND rs_outcome-lines IS NOT INITIAL ).
  ENDMETHOD.

ENDCLASS.
