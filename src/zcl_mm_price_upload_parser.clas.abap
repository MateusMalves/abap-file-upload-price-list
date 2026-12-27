*&---------------------------------------------------------------------*
*& Class ZCL_MM_PRICE_UPLOAD_PARSER
*&---------------------------------------------------------------------*
*& Syntactic layer of a purchasing price-list file upload.
*&
*& File contract (documented, enforced, never guessed):
*&   header : MATNR;WERKS;LIFNR;NETPR;WAERS;DATAB;DATBI;MEINS
*&   price  : pt-BR decimal comma, dot as thousand separator
*&            (1.234,56) - the separator is ";" precisely so the
*&            comma can be the decimal mark
*&   dates  : YYYYMMDD, real calendar dates (leap year checked)
*&   codes  : trimmed and upper-cased; lengths checked per field
*&
*& The parser collects EVERY error of EVERY line instead of
*& stopping at the first one, and a line only reaches the result
*& table when it is fully clean. Nothing is written anywhere:
*& this class is pure (raw lines in, typed lines + errors out),
*& the same split as a Python csv/validation module that a
*& service layer calls before touching the database.
*&---------------------------------------------------------------------*
CLASS zcl_mm_price_upload_parser DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    TYPES: BEGIN OF ty_line,
             line_no  TYPE i,
             material TYPE string,
             plant    TYPE string,
             supplier TYPE string,
             price    TYPE p LENGTH 16 DECIMALS 2,
             currency TYPE string,
             valid_from TYPE d,
             valid_to   TYPE d,
             unit     TYPE string,
           END OF ty_line,
           ty_lines TYPE STANDARD TABLE OF ty_line WITH EMPTY KEY.

    TYPES: BEGIN OF ty_error,
             line_no TYPE i,
             field   TYPE string,
             code    TYPE string,
             message TYPE string,
           END OF ty_error,
           ty_errors TYPE STANDARD TABLE OF ty_error WITH EMPTY KEY.

    TYPES: BEGIN OF ty_result,
             lines  TYPE ty_lines,
             errors TYPE ty_errors,
           END OF ty_result.

    CONSTANTS gc_header TYPE string
      VALUE 'MATNR;WERKS;LIFNR;NETPR;WAERS;DATAB;DATBI;MEINS'.
    CONSTANTS gc_max_lines TYPE i VALUE 10000.

    "! Parse raw file lines. Wrong header or empty file returns a
    "! single file-level error and no lines: parsing garbage under
    "! a guessed layout is how wrong prices reach a database.
    METHODS parse
      IMPORTING
        it_raw          TYPE string_table
      RETURNING
        VALUE(rs_result) TYPE ty_result.

  PRIVATE SECTION.
    METHODS add_error
      IMPORTING
        iv_line_no TYPE i
        iv_field   TYPE string
        iv_code    TYPE string
        iv_message TYPE string
      RETURNING
        VALUE(rs_error) TYPE ty_error.

    METHODS parse_price
      IMPORTING
        iv_raw          TYPE string
      RETURNING
        VALUE(rv_price) TYPE p
      RAISING
        zcx_mm_upload_invalid.

    METHODS parse_date
      IMPORTING
        iv_raw         TYPE string
      RETURNING
        VALUE(rv_date) TYPE d
      RAISING
        zcx_mm_upload_invalid.

    METHODS is_leap_year
      IMPORTING
        iv_year        TYPE i
      RETURNING
        VALUE(rv_yes)  TYPE abap_bool.

ENDCLASS.


CLASS zcl_mm_price_upload_parser IMPLEMENTATION.

  METHOD parse.
    IF it_raw IS INITIAL.
      APPEND add_error( iv_line_no = 0 iv_field = '' iv_code = 'EMPTY_FILE'
                 iv_message = 'File has no lines'
                 ) TO rs_result-errors.
      RETURN.
    ENDIF.

    IF lines( it_raw ) > gc_max_lines + 1.
      APPEND add_error( iv_line_no = 0 iv_field = '' iv_code = 'TOO_MANY_LINES'
                 iv_message = |File exceeds { gc_max_lines } data lines|
                 ) TO rs_result-errors.
      RETURN.
    ENDIF.

    DATA(lv_header) = to_upper( condense( it_raw[ 1 ] ) ).
    IF lv_header <> gc_header.
      APPEND add_error( iv_line_no = 1 iv_field = '' iv_code = 'HEADER_MISMATCH'
                 iv_message = |Expected header { gc_header }|
                 ) TO rs_result-errors.
      RETURN.
    ENDIF.

    LOOP AT it_raw INTO DATA(lv_raw) FROM 2.
      DATA(lv_line_no) = sy-tabix.
      IF condense( lv_raw ) IS INITIAL.
        CONTINUE.
      ENDIF.

      DATA(lt_fields) = VALUE string_table( ).
      SPLIT lv_raw AT ';' INTO TABLE lt_fields.
      IF lines( lt_fields ) <> 8.
        APPEND add_error( iv_line_no = lv_line_no iv_field = ''
                   iv_code = 'FIELD_COUNT'
                   iv_message = |Expected 8 fields, got { lines( lt_fields ) }|
                   ) TO rs_result-errors.
        CONTINUE.
      ENDIF.

      DATA(lv_errors_before) = lines( rs_result-errors ).
      DATA(ls_line) = VALUE ty_line( line_no = lv_line_no ).
      ls_line-material = to_upper( condense( lt_fields[ 1 ] ) ).
      ls_line-plant    = to_upper( condense( lt_fields[ 2 ] ) ).
      ls_line-supplier = to_upper( condense( lt_fields[ 3 ] ) ).
      ls_line-currency = to_upper( condense( lt_fields[ 5 ] ) ).
      ls_line-unit     = to_upper( condense( lt_fields[ 8 ] ) ).

      IF NOT matches( val = ls_line-material
                      regex = '^[A-Z0-9][A-Z0-9_-]{0,17}$' ).
        APPEND add_error( iv_line_no = lv_line_no iv_field = 'MATNR'
                   iv_code = 'MATERIAL_INVALID'
                   iv_message = 'Material must be 1-18 chars [A-Z0-9_-]'
                   ) TO rs_result-errors.
      ENDIF.
      IF NOT matches( val = ls_line-plant regex = '^[A-Z0-9]{4}$' ).
        APPEND add_error( iv_line_no = lv_line_no iv_field = 'WERKS'
                   iv_code = 'PLANT_INVALID'
                   iv_message = 'Plant must be exactly 4 chars [A-Z0-9]'
                   ) TO rs_result-errors.
      ENDIF.
      IF NOT matches( val = ls_line-supplier
                      regex = '^[A-Z0-9][A-Z0-9_-]{0,9}$' ).
        APPEND add_error( iv_line_no = lv_line_no iv_field = 'LIFNR'
                   iv_code = 'SUPPLIER_INVALID'
                   iv_message = 'Supplier must be 1-10 chars [A-Z0-9_-]'
                   ) TO rs_result-errors.
      ENDIF.
      IF NOT matches( val = ls_line-currency regex = '^[A-Z]{3}$' ).
        APPEND add_error( iv_line_no = lv_line_no iv_field = 'WAERS'
                   iv_code = 'CURRENCY_INVALID'
                   iv_message = 'Currency must be 3 letters'
                   ) TO rs_result-errors.
      ENDIF.
      IF NOT matches( val = ls_line-unit regex = '^[A-Z0-9]{2,3}$' ).
        APPEND add_error( iv_line_no = lv_line_no iv_field = 'MEINS'
                   iv_code = 'UNIT_INVALID'
                   iv_message = 'Unit must be 2-3 chars [A-Z0-9]'
                   ) TO rs_result-errors.
      ENDIF.

      TRY.
          ls_line-price = parse_price( condense( lt_fields[ 4 ] ) ).
          IF ls_line-price <= 0.
            APPEND add_error( iv_line_no = lv_line_no iv_field = 'NETPR'
                       iv_code = 'PRICE_NOT_POSITIVE'
                       iv_message = 'Price must be greater than zero'
                       ) TO rs_result-errors.
          ENDIF.
        CATCH zcx_mm_upload_invalid INTO DATA(lx_price).
          APPEND add_error( iv_line_no = lv_line_no iv_field = 'NETPR'
                     iv_code = 'PRICE_FORMAT'
                     iv_message = lx_price->mv_detail
                     ) TO rs_result-errors.
      ENDTRY.

      TRY.
          ls_line-valid_from = parse_date( condense( lt_fields[ 6 ] ) ).
        CATCH zcx_mm_upload_invalid INTO DATA(lx_from).
          APPEND add_error( iv_line_no = lv_line_no iv_field = 'DATAB'
                     iv_code = 'DATE_FORMAT'
                     iv_message = lx_from->mv_detail
                     ) TO rs_result-errors.
      ENDTRY.

      TRY.
          ls_line-valid_to = parse_date( condense( lt_fields[ 7 ] ) ).
        CATCH zcx_mm_upload_invalid INTO DATA(lx_to).
          APPEND add_error( iv_line_no = lv_line_no iv_field = 'DATBI'
                     iv_code = 'DATE_FORMAT'
                     iv_message = lx_to->mv_detail
                     ) TO rs_result-errors.
      ENDTRY.

      IF ls_line-valid_from IS NOT INITIAL
         AND ls_line-valid_to IS NOT INITIAL
         AND ls_line-valid_from > ls_line-valid_to.
        APPEND add_error( iv_line_no = lv_line_no iv_field = 'DATBI'
                   iv_code = 'PERIOD_INVERTED'
                   iv_message = 'Valid-from is after valid-to'
                   ) TO rs_result-errors.
      ENDIF.

      IF lines( rs_result-errors ) = lv_errors_before.
        APPEND ls_line TO rs_result-lines.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD add_error.
    rs_error = VALUE ty_error( line_no = iv_line_no
                               field   = iv_field
                               code    = iv_code
                               message = iv_message ).
  ENDMETHOD.

  METHOD parse_price.
    " pt-BR only, by contract: 1234 / 1234,5 / 1.234,56.
    " "1234.56" is rejected instead of being read as 123456 -
    " ambiguous money formats are refused, never guessed.
    IF NOT matches(
        val   = iv_raw
        regex = '^([0-9]{1,3}(\.[0-9]{3})+|[0-9]+)(,[0-9]{1,2})?$' ).
      RAISE EXCEPTION TYPE zcx_mm_upload_invalid
        EXPORTING
          iv_detail = |Price "{ iv_raw }" is not pt-BR (ex.: 1.234,56)|.
    ENDIF.
    DATA(lv_normalized) = replace( val = iv_raw sub = '.' with = ''
                                   occ = 0 ).
    lv_normalized = replace( val = lv_normalized sub = ',' with = '.' ).
    rv_price = lv_normalized.
  ENDMETHOD.

  METHOD parse_date.
    IF NOT matches( val = iv_raw regex = '^[0-9]{8}$' ).
      RAISE EXCEPTION TYPE zcx_mm_upload_invalid
        EXPORTING
          iv_detail = |Date "{ iv_raw }" is not YYYYMMDD|.
    ENDIF.
    DATA(lv_year)  = CONV i( substring( val = iv_raw off = 0 len = 4 ) ).
    DATA(lv_month) = CONV i( substring( val = iv_raw off = 4 len = 2 ) ).
    DATA(lv_day)   = CONV i( substring( val = iv_raw off = 6 len = 2 ) ).
    DATA(lt_days) = VALUE int4_table(
      ( 31 ) ( 28 ) ( 31 ) ( 30 ) ( 31 ) ( 30 )
      ( 31 ) ( 31 ) ( 30 ) ( 31 ) ( 30 ) ( 31 ) ).
    IF lv_month < 1 OR lv_month > 12.
      RAISE EXCEPTION TYPE zcx_mm_upload_invalid
        EXPORTING
          iv_detail = |Date "{ iv_raw }" has no such month|.
    ENDIF.
    DATA(lv_max_day) = lt_days[ lv_month ].
    IF lv_month = 2 AND is_leap_year( lv_year ) = abap_true.
      lv_max_day = 29.
    ENDIF.
    IF lv_day < 1 OR lv_day > lv_max_day.
      RAISE EXCEPTION TYPE zcx_mm_upload_invalid
        EXPORTING
          iv_detail = |Date "{ iv_raw }" has no such day|.
    ENDIF.
    rv_date = iv_raw.
  ENDMETHOD.

  METHOD is_leap_year.
    rv_yes = xsdbool(
      iv_year MOD 4 = 0 AND ( iv_year MOD 100 <> 0
                              OR iv_year MOD 400 = 0 ) ).
  ENDMETHOD.

ENDCLASS.
