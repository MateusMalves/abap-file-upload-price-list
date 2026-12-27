*&---------------------------------------------------------------------*
*& Report ZMM_PRICE_UPLOAD
*&---------------------------------------------------------------------*
*& Dry-run upload of a purchasing price-list file: read, parse,
*& validate, report - and write NOTHING. The write step belongs
*& to the BAPI step of the ladder and must sit behind the
*& service gate (is_ready = zero errors), never inside the
*& report. Thin by design: selection screen in, ALV out, every
*& rule in ZCL_MM_PRICE_UPLOAD_* where ABAP Unit can reach it.
*&---------------------------------------------------------------------*
REPORT zmm_price_upload.

SELECTION-SCREEN BEGIN OF BLOCK b1 WITH FRAME TITLE TEXT-001.
  PARAMETERS p_file TYPE string LOWER CASE OBLIGATORY.
  PARAMETERS p_srv  TYPE abap_bool AS CHECKBOX.
SELECTION-SCREEN END OF BLOCK b1.

AT SELECTION-SCREEN ON VALUE-REQUEST FOR p_file.
  PERFORM file_dialog.

START-OF-SELECTION.
  PERFORM run.

FORM file_dialog.
  DATA(lt_files) = VALUE filetable( ).
  DATA(lv_rc) = 0.
  cl_gui_frontend_services=>file_open_dialog(
    EXPORTING
      window_title      = 'Price-list file (CSV, ; separator)'
      default_extension = 'csv'
      file_filter       = 'CSV files (*.csv)|*.csv|All files (*.*)|*.*'
    CHANGING
      file_table        = lt_files
      rc                = lv_rc
    EXCEPTIONS
      file_open_dialog_failed = 1
      cntl_error              = 2
      error_no_gui            = 3
      not_supported_by_gui    = 4
      OTHERS                  = 5 ).
  IF sy-subrc = 0 AND lv_rc > 0 AND lt_files IS NOT INITIAL.
    p_file = lt_files[ 1 ]-filename.
  ENDIF.
ENDFORM.

FORM run.
  DATA(lo_reader) = NEW zcl_mm_upload_file_reader( ).
  TRY.
      DATA(lt_raw) = COND string_table(
        WHEN p_srv = abap_true
        THEN lo_reader->read_server( p_file )
        ELSE lo_reader->read_frontend( p_file ) ).
    CATCH zcx_mm_upload_invalid INTO DATA(lx_read).
      MESSAGE lx_read->mv_detail TYPE 'E'.
      RETURN.
  ENDTRY.

  DATA(ls_outcome) = NEW zcl_mm_price_upload_service( )->run( lt_raw ).

  IF ls_outcome-is_ready = abap_true.
    MESSAGE |Dry-run OK: { ls_outcome-valid_count } valid line(s), |
         && |nothing written| TYPE 'S'.
    PERFORM display_lines USING ls_outcome-lines.
  ELSE.
    MESSAGE |Dry-run refused: { ls_outcome-error_count } error(s), |
         && |nothing written - fix the file and re-run| TYPE 'E'
            DISPLAY LIKE 'S'.
    PERFORM display_errors USING ls_outcome-errors.
  ENDIF.
ENDFORM.

FORM display_lines
  USING ut_lines TYPE zcl_mm_price_upload_parser=>ty_lines.
  DATA(lt_copy) = ut_lines.
  TRY.
      cl_salv_table=>factory(
        IMPORTING
          r_salv_table = DATA(lo_alv)
        CHANGING
          t_table      = lt_copy ).
      lo_alv->get_functions( )->set_all( abap_true ).
      lo_alv->display( ).
    CATCH cx_salv_msg INTO DATA(lx_salv).
      MESSAGE lx_salv->get_text( ) TYPE 'E'.
  ENDTRY.
ENDFORM.

FORM display_errors
  USING ut_errors TYPE zcl_mm_price_upload_parser=>ty_errors.
  DATA(lt_copy) = ut_errors.
  TRY.
      cl_salv_table=>factory(
        IMPORTING
          r_salv_table = DATA(lo_alv)
        CHANGING
          t_table      = lt_copy ).
      lo_alv->get_functions( )->set_all( abap_true ).
      lo_alv->display( ).
    CATCH cx_salv_msg INTO DATA(lx_salv).
      MESSAGE lx_salv->get_text( ) TYPE 'E'.
  ENDTRY.
ENDFORM.
