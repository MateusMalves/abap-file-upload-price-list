*&---------------------------------------------------------------------*
*& Class ZCL_MM_PRICE_UPLOAD_VALIDATOR
*&---------------------------------------------------------------------*
*& Semantic layer: rules that only exist BETWEEN lines.
*& A single line can be perfectly formed and still be wrong
*& because another line already prices the same
*& material/plant/supplier over an overlapping validity period.
*&
*& Algorithm (the one a database would enforce with an exclusion
*& constraint, done in memory because the file is not in a table
*& yet): sort by key + valid-from, then one pass comparing each
*& line with the previous line of the same key.
*&   same key, same period      -> DUPLICATE_KEY
*&   same key, overlapping      -> PERIOD_OVERLAP
*&   same key, adjacent periods -> fine (price change over time)
*&
*& Pure class: typed lines in, errors out, no SELECT. Checking
*& the file against data already in SAP (material exists,
*& supplier exists) needs a system and is deliberately out of
*& scope here - see README limitations, not silently skipped.
*&---------------------------------------------------------------------*
CLASS zcl_mm_price_upload_validator DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    METHODS validate
      IMPORTING
        it_lines         TYPE zcl_mm_price_upload_parser=>ty_lines
      RETURNING
        VALUE(rt_errors) TYPE zcl_mm_price_upload_parser=>ty_errors.

ENDCLASS.


CLASS zcl_mm_price_upload_validator IMPLEMENTATION.

  METHOD validate.
    IF it_lines IS INITIAL.
      APPEND VALUE zcl_mm_price_upload_parser=>ty_error(
        line_no = 0 field = '' code = 'NO_VALID_LINES'
        message = 'No syntactically valid line to validate' )
        TO rt_errors.
      RETURN.
    ENDIF.

    DATA(lt_sorted) = it_lines.
    SORT lt_sorted BY material plant supplier valid_from valid_to.

    DATA(ls_previous) = VALUE zcl_mm_price_upload_parser=>ty_line( ).
    LOOP AT lt_sorted INTO DATA(ls_line).
      DATA(lv_same_key) = xsdbool(
        ls_previous IS NOT INITIAL
        AND ls_line-material = ls_previous-material
        AND ls_line-plant    = ls_previous-plant
        AND ls_line-supplier = ls_previous-supplier ).

      IF lv_same_key = abap_true.
        IF ls_line-valid_from = ls_previous-valid_from
           AND ls_line-valid_to = ls_previous-valid_to.
          APPEND VALUE zcl_mm_price_upload_parser=>ty_error(
            line_no = ls_line-line_no field = 'MATNR'
            code = 'DUPLICATE_KEY'
            message = |Same key and period as line {
                        ls_previous-line_no }| )
            TO rt_errors.
        ELSEIF ls_line-valid_from <= ls_previous-valid_to.
          APPEND VALUE zcl_mm_price_upload_parser=>ty_error(
            line_no = ls_line-line_no field = 'DATAB'
            code = 'PERIOD_OVERLAP'
            message = |Period overlaps line { ls_previous-line_no } | &&
                      |for the same material/plant/supplier| )
            TO rt_errors.
        ENDIF.
      ENDIF.

      " Keep the widest period seen for the key as the reference:
      " with sorted input, a long period can overlap a line that
      " does not overlap its immediate neighbour.
      IF lv_same_key = abap_false
         OR ls_line-valid_to > ls_previous-valid_to.
        ls_previous = ls_line.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

ENDCLASS.
