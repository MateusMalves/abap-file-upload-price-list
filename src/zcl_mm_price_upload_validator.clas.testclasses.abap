*&---------------------------------------------------------------------*
*& ABAP Unit tests for ZCL_MM_PRICE_UPLOAD_VALIDATOR and the
*& all-or-nothing service gate. Not executed in this environment
*& (no SAP system) - see README.
*&---------------------------------------------------------------------*
CLASS ltcl_validator DEFINITION FINAL FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PRIVATE SECTION.
    METHODS adjacent_periods_ok FOR TESTING.
    METHODS duplicate_key_rejected FOR TESTING.
    METHODS overlapping_period_rejected FOR TESTING.
    METHODS long_period_overlaps_later FOR TESTING.
    METHODS different_supplier_no_conflict FOR TESTING.
    METHODS different_plant_no_conflict FOR TESTING.
    METHODS empty_input_rejected FOR TESTING.
    METHODS unsorted_input_still_checked FOR TESTING.

    METHODS line
      IMPORTING
        iv_no       TYPE i
        iv_material TYPE string DEFAULT 'MAT-100'
        iv_plant    TYPE string DEFAULT '1000'
        iv_supplier TYPE string DEFAULT 'FORN01'
        iv_from     TYPE d
        iv_to       TYPE d
      RETURNING
        VALUE(rs_line) TYPE zcl_mm_price_upload_parser=>ty_line.
ENDCLASS.


CLASS ltcl_validator IMPLEMENTATION.

  METHOD line.
    rs_line = VALUE #( line_no = iv_no material = iv_material
                       plant = iv_plant supplier = iv_supplier
                       price = '10.50' currency = 'BRL'
                       valid_from = iv_from valid_to = iv_to
                       unit = 'UN' ).
  ENDMETHOD.

  METHOD adjacent_periods_ok.
    " Price change over time: Dec ends, Jan starts. No overlap.
    DATA(lt_errors) = NEW zcl_mm_price_upload_validator( )->validate(
      VALUE #( ( line( iv_no = 2 iv_from = '20270101'
                       iv_to = '20271231' ) )
               ( line( iv_no = 3 iv_from = '20280101'
                       iv_to = '20281231' ) ) ) ).
    cl_abap_unit_assert=>assert_initial( lt_errors ).
  ENDMETHOD.

  METHOD duplicate_key_rejected.
    DATA(lt_errors) = NEW zcl_mm_price_upload_validator( )->validate(
      VALUE #( ( line( iv_no = 2 iv_from = '20270101'
                       iv_to = '20271231' ) )
               ( line( iv_no = 3 iv_from = '20270101'
                       iv_to = '20271231' ) ) ) ).
    cl_abap_unit_assert=>assert_equals(
      act = lines( lt_errors ) exp = 1 ).
    cl_abap_unit_assert=>assert_equals(
      act = lt_errors[ 1 ]-code exp = 'DUPLICATE_KEY' ).
    cl_abap_unit_assert=>assert_equals(
      act = lt_errors[ 1 ]-line_no exp = 3 ).
  ENDMETHOD.

  METHOD overlapping_period_rejected.
    DATA(lt_errors) = NEW zcl_mm_price_upload_validator( )->validate(
      VALUE #( ( line( iv_no = 2 iv_from = '20270101'
                       iv_to = '20271231' ) )
               ( line( iv_no = 3 iv_from = '20270601'
                       iv_to = '20280531' ) ) ) ).
    cl_abap_unit_assert=>assert_equals(
      act = lt_errors[ 1 ]-code exp = 'PERIOD_OVERLAP' ).
  ENDMETHOD.

  METHOD long_period_overlaps_later.
    " Line 3 does not overlap line 4's neighbour check alone if
    " the reference were only the previous line: the long period
    " of line 2 must stay the reference for the whole key.
    DATA(lt_errors) = NEW zcl_mm_price_upload_validator( )->validate(
      VALUE #( ( line( iv_no = 2 iv_from = '20270101'
                       iv_to = '20281231' ) )
               ( line( iv_no = 3 iv_from = '20270201'
                       iv_to = '20270228' ) )
               ( line( iv_no = 4 iv_from = '20280101'
                       iv_to = '20280131' ) ) ) ).
    cl_abap_unit_assert=>assert_equals(
      act = lines( lt_errors ) exp = 2 ).
  ENDMETHOD.

  METHOD different_supplier_no_conflict.
    DATA(lt_errors) = NEW zcl_mm_price_upload_validator( )->validate(
      VALUE #( ( line( iv_no = 2 iv_from = '20270101'
                       iv_to = '20271231' ) )
               ( line( iv_no = 3 iv_supplier = 'FORN02'
                       iv_from = '20270101' iv_to = '20271231' ) ) ) ).
    cl_abap_unit_assert=>assert_initial( lt_errors ).
  ENDMETHOD.

  METHOD different_plant_no_conflict.
    DATA(lt_errors) = NEW zcl_mm_price_upload_validator( )->validate(
      VALUE #( ( line( iv_no = 2 iv_from = '20270101'
                       iv_to = '20271231' ) )
               ( line( iv_no = 3 iv_plant = '2000'
                       iv_from = '20270101' iv_to = '20271231' ) ) ) ).
    cl_abap_unit_assert=>assert_initial( lt_errors ).
  ENDMETHOD.

  METHOD empty_input_rejected.
    DATA(lt_errors) = NEW zcl_mm_price_upload_validator( )->validate(
      VALUE #( ) ).
    cl_abap_unit_assert=>assert_equals(
      act = lt_errors[ 1 ]-code exp = 'NO_VALID_LINES' ).
  ENDMETHOD.

  METHOD unsorted_input_still_checked.
    DATA(lt_errors) = NEW zcl_mm_price_upload_validator( )->validate(
      VALUE #( ( line( iv_no = 3 iv_from = '20270601'
                       iv_to = '20280531' ) )
               ( line( iv_no = 2 iv_from = '20270101'
                       iv_to = '20271231' ) ) ) ).
    cl_abap_unit_assert=>assert_equals(
      act = lines( lt_errors ) exp = 1 ).
    cl_abap_unit_assert=>assert_equals(
      act = lt_errors[ 1 ]-code exp = 'PERIOD_OVERLAP' ).
  ENDMETHOD.

ENDCLASS.


CLASS ltcl_service_gate DEFINITION FINAL FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PRIVATE SECTION.
    METHODS clean_file_is_ready FOR TESTING.
    METHODS one_bad_line_blocks_all FOR TESTING.
    METHODS overlap_blocks_all FOR TESTING.
    METHODS header_only_not_ready FOR TESTING.
    METHODS overlap_plus_parse_error FOR TESTING.
ENDCLASS.


CLASS ltcl_service_gate IMPLEMENTATION.

  METHOD clean_file_is_ready.
    DATA(ls) = NEW zcl_mm_price_upload_service( )->run(
      VALUE string_table(
        ( zcl_mm_price_upload_parser=>gc_header )
        ( 'MAT-100;1000;FORN01;10,50;BRL;20270101;20271231;UN' )
        ( 'MAT-100;1000;FORN01;11,00;BRL;20280101;20281231;UN' ) ) ).
    cl_abap_unit_assert=>assert_equals(
      act = ls-is_ready exp = abap_true ).
    cl_abap_unit_assert=>assert_equals(
      act = ls-valid_count exp = 2 ).
    cl_abap_unit_assert=>assert_equals(
      act = ls-error_count exp = 0 ).
  ENDMETHOD.

  METHOD one_bad_line_blocks_all.
    " All-or-nothing: 1 good + 1 bad = not ready, even though a
    " valid line exists. Partial writes are the bug this prevents.
    DATA(ls) = NEW zcl_mm_price_upload_service( )->run(
      VALUE string_table(
        ( zcl_mm_price_upload_parser=>gc_header )
        ( 'MAT-100;1000;FORN01;10,50;BRL;20270101;20271231;UN' )
        ( 'MAT-200;1000;FORN01;0,00;BRL;20270101;20271231;UN' ) ) ).
    cl_abap_unit_assert=>assert_equals(
      act = ls-is_ready exp = abap_false ).
    cl_abap_unit_assert=>assert_equals(
      act = ls-valid_count exp = 1 ).
  ENDMETHOD.

  METHOD overlap_blocks_all.
    DATA(ls) = NEW zcl_mm_price_upload_service( )->run(
      VALUE string_table(
        ( zcl_mm_price_upload_parser=>gc_header )
        ( 'MAT-100;1000;FORN01;10,50;BRL;20270101;20271231;UN' )
        ( 'MAT-100;1000;FORN01;11,00;BRL;20270601;20280531;UN' ) ) ).
    cl_abap_unit_assert=>assert_equals(
      act = ls-is_ready exp = abap_false ).
    cl_abap_unit_assert=>assert_equals(
      act = ls-errors[ 1 ]-code exp = 'PERIOD_OVERLAP' ).
  ENDMETHOD.

  METHOD overlap_plus_parse_error.
    " One report, both layers: overlap among the clean lines is
    " reported even though another line failed parsing.
    DATA(ls) = NEW zcl_mm_price_upload_service( )->run(
      VALUE string_table(
        ( zcl_mm_price_upload_parser=>gc_header )
        ( 'MAT-100;1000;FORN01;10,50;BRL;20270101;20271231;UN' )
        ( 'MAT-100;1000;FORN01;11,00;BRL;20270601;20280531;UN' )
        ( 'MAT-200;1000;FORN01;0,00;BRL;20270101;20271231;UN' ) ) ).
    cl_abap_unit_assert=>assert_equals(
      act = ls-is_ready exp = abap_false ).
    cl_abap_unit_assert=>assert_equals(
      act = ls-error_count exp = 2 ).
  ENDMETHOD.

  METHOD header_only_not_ready.
    DATA(ls) = NEW zcl_mm_price_upload_service( )->run(
      VALUE string_table(
        ( zcl_mm_price_upload_parser=>gc_header ) ) ).
    cl_abap_unit_assert=>assert_equals(
      act = ls-is_ready exp = abap_false ).
  ENDMETHOD.

ENDCLASS.
