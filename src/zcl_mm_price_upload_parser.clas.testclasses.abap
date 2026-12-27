*&---------------------------------------------------------------------*
*& ABAP Unit tests for ZCL_MM_PRICE_UPLOAD_PARSER.
*& Pure class, so every contract rule is proven without a file,
*& a frontend or a database. Not executed in this environment
*& (no SAP system) - see README, same honesty rule as before.
*&---------------------------------------------------------------------*
CLASS ltcl_parser DEFINITION FINAL FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PRIVATE SECTION.
    DATA mo_parser TYPE REF TO zcl_mm_price_upload_parser.

    METHODS setup.
    METHODS valid_line_parses_typed FOR TESTING.
    METHODS ptbr_price_with_thousand FOR TESTING.
    METHODS dot_decimal_price_rejected FOR TESTING.
    METHODS zero_price_rejected FOR TESTING.
    METHODS wrong_header_refuses_file FOR TESTING.
    METHODS empty_file_refused FOR TESTING.
    METHODS header_only_yields_no_lines FOR TESTING.
    METHODS field_count_checked FOR TESTING.
    METHODS all_errors_of_line_collected FOR TESTING.
    METHODS bad_line_does_not_block_good FOR TESTING.
    METHODS leap_day_accepted FOR TESTING.
    METHODS fake_leap_day_rejected FOR TESTING.
    METHODS inverted_period_rejected FOR TESTING.
    METHODS codes_trimmed_and_uppercased FOR TESTING.
    METHODS blank_lines_skipped FOR TESTING.

    METHODS parse_one
      IMPORTING
        iv_line         TYPE string
      RETURNING
        VALUE(rs_result) TYPE zcl_mm_price_upload_parser=>ty_result.

    METHODS assert_single_code
      IMPORTING
        is_result TYPE zcl_mm_price_upload_parser=>ty_result
        iv_code   TYPE string.
ENDCLASS.


CLASS ltcl_parser IMPLEMENTATION.

  METHOD setup.
    mo_parser = NEW #( ).
  ENDMETHOD.

  METHOD parse_one.
    rs_result = mo_parser->parse( VALUE string_table(
      ( zcl_mm_price_upload_parser=>gc_header )
      ( iv_line ) ) ).
  ENDMETHOD.

  METHOD assert_single_code.
    cl_abap_unit_assert=>assert_equals(
      act = lines( is_result-errors ) exp = 1
      msg = 'expected exactly one error' ).
    cl_abap_unit_assert=>assert_equals(
      act = is_result-errors[ 1 ]-code exp = iv_code ).
    cl_abap_unit_assert=>assert_initial( is_result-lines ).
  ENDMETHOD.

  METHOD valid_line_parses_typed.
    DATA(ls) = parse_one(
      'MAT-100;1000;FORN01;10,50;BRL;20270101;20271231;UN' ).
    cl_abap_unit_assert=>assert_initial( ls-errors ).
    cl_abap_unit_assert=>assert_equals(
      act = lines( ls-lines ) exp = 1 ).
    DATA(ls_line) = ls-lines[ 1 ].
    cl_abap_unit_assert=>assert_equals(
      act = ls_line-line_no exp = 2 ).
    cl_abap_unit_assert=>assert_equals(
      act = ls_line-price exp = '10.50' ).
    cl_abap_unit_assert=>assert_equals(
      act = ls_line-valid_from exp = '20270101' ).
  ENDMETHOD.

  METHOD ptbr_price_with_thousand.
    DATA(ls) = parse_one(
      'MAT-100;1000;FORN01;1.234,56;BRL;20270101;20271231;UN' ).
    cl_abap_unit_assert=>assert_initial( ls-errors ).
    cl_abap_unit_assert=>assert_equals(
      act = ls-lines[ 1 ]-price exp = '1234.56' ).
  ENDMETHOD.

  METHOD dot_decimal_price_rejected.
    " 1234.56 under a pt-BR contract is ambiguous money: refused,
    " never silently read as 123456.
    assert_single_code(
      is_result = parse_one(
        'MAT-100;1000;FORN01;1234.56;BRL;20270101;20271231;UN' )
      iv_code = 'PRICE_FORMAT' ).
  ENDMETHOD.

  METHOD zero_price_rejected.
    assert_single_code(
      is_result = parse_one(
        'MAT-100;1000;FORN01;0,00;BRL;20270101;20271231;UN' )
      iv_code = 'PRICE_NOT_POSITIVE' ).
  ENDMETHOD.

  METHOD wrong_header_refuses_file.
    DATA(ls) = mo_parser->parse( VALUE string_table(
      ( 'material;plant;supplier' )
      ( 'MAT-100;1000;FORN01;10,50;BRL;20270101;20271231;UN' ) ) ).
    assert_single_code( is_result = ls iv_code = 'HEADER_MISMATCH' ).
  ENDMETHOD.

  METHOD empty_file_refused.
    DATA(ls) = mo_parser->parse( VALUE string_table( ) ).
    assert_single_code( is_result = ls iv_code = 'EMPTY_FILE' ).
  ENDMETHOD.

  METHOD header_only_yields_no_lines.
    DATA(ls) = mo_parser->parse( VALUE string_table(
      ( zcl_mm_price_upload_parser=>gc_header ) ) ).
    cl_abap_unit_assert=>assert_initial( ls-errors ).
    cl_abap_unit_assert=>assert_initial( ls-lines ).
  ENDMETHOD.

  METHOD field_count_checked.
    assert_single_code(
      is_result = parse_one( 'MAT-100;1000;FORN01' )
      iv_code = 'FIELD_COUNT' ).
  ENDMETHOD.

  METHOD all_errors_of_line_collected.
    " Bad plant AND bad currency AND bad unit in one line: the
    " user gets all three at once, not one per upload attempt.
    DATA(ls) = parse_one(
      'MAT-100;10;FORN01;10,50;BR;20270101;20271231;U' ).
    cl_abap_unit_assert=>assert_equals(
      act = lines( ls-errors ) exp = 3 ).
    cl_abap_unit_assert=>assert_initial( ls-lines ).
  ENDMETHOD.

  METHOD bad_line_does_not_block_good.
    DATA(ls) = mo_parser->parse( VALUE string_table(
      ( zcl_mm_price_upload_parser=>gc_header )
      ( 'MAT-100;1000;FORN01;10,50;BRL;20270101;20271231;UN' )
      ( 'MAT-200;1000;FORN01;-1,00;BRL;20270101;20271231;UN' ) ) ).
    cl_abap_unit_assert=>assert_equals(
      act = lines( ls-lines ) exp = 1 ).
    cl_abap_unit_assert=>assert_equals(
      act = ls-errors[ 1 ]-line_no exp = 3 ).
  ENDMETHOD.

  METHOD leap_day_accepted.
    DATA(ls) = parse_one(
      'MAT-100;1000;FORN01;10,50;BRL;20280229;20281231;UN' ).
    cl_abap_unit_assert=>assert_initial( ls-errors ).
  ENDMETHOD.

  METHOD fake_leap_day_rejected.
    assert_single_code(
      is_result = parse_one(
        'MAT-100;1000;FORN01;10,50;BRL;20270229;20271231;UN' )
      iv_code = 'DATE_FORMAT' ).
  ENDMETHOD.

  METHOD inverted_period_rejected.
    assert_single_code(
      is_result = parse_one(
        'MAT-100;1000;FORN01;10,50;BRL;20271231;20270101;UN' )
      iv_code = 'PERIOD_INVERTED' ).
  ENDMETHOD.

  METHOD codes_trimmed_and_uppercased.
    DATA(ls) = parse_one(
      ' mat-100 ; 1000 ; forn01 ;10,50; brl ;20270101;20271231; un ' ).
    cl_abap_unit_assert=>assert_initial( ls-errors ).
    cl_abap_unit_assert=>assert_equals(
      act = ls-lines[ 1 ]-material exp = 'MAT-100' ).
    cl_abap_unit_assert=>assert_equals(
      act = ls-lines[ 1 ]-currency exp = 'BRL' ).
  ENDMETHOD.

  METHOD blank_lines_skipped.
    DATA(ls) = mo_parser->parse( VALUE string_table(
      ( zcl_mm_price_upload_parser=>gc_header )
      ( '' )
      ( 'MAT-100;1000;FORN01;10,50;BRL;20270101;20271231;UN' )
      ( '' ) ) ).
    cl_abap_unit_assert=>assert_initial( ls-errors ).
    cl_abap_unit_assert=>assert_equals(
      act = ls-lines[ 1 ]-line_no exp = 3 ).
  ENDMETHOD.

ENDCLASS.
