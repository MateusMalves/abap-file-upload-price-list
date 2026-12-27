*&---------------------------------------------------------------------*
*& Class ZCL_MM_UPLOAD_FILE_READER
*&---------------------------------------------------------------------*
*& The only class that touches the outside world: raw lines in.
*& Two sources, because SAP uploads live in two worlds:
*&   frontend - file on the user's PC, read via GUI_UPLOAD
*&              (CL_GUI_FRONTEND_SERVICES); dialog only, a
*&              background job has no frontend to read from
*&   server   - file on the application server, read via
*&              OPEN DATASET; the only option in background
*& Both return the same string_table, so parser/validator/
*& service never know (or care) where the lines came from -
*& the port/adapter split from backend work, in ABAP clothes.
*&---------------------------------------------------------------------*
CLASS zcl_mm_upload_file_reader DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    METHODS read_frontend
      IMPORTING
        iv_path         TYPE string
      RETURNING
        VALUE(rt_lines) TYPE string_table
      RAISING
        zcx_mm_upload_invalid.

    METHODS read_server
      IMPORTING
        iv_path         TYPE string
      RETURNING
        VALUE(rt_lines) TYPE string_table
      RAISING
        zcx_mm_upload_invalid.

  PRIVATE SECTION.
    METHODS require_path
      IMPORTING
        iv_path TYPE string
      RAISING
        zcx_mm_upload_invalid.

ENDCLASS.


CLASS zcl_mm_upload_file_reader IMPLEMENTATION.

  METHOD read_frontend.
    require_path( iv_path ).
    TRY.
        cl_gui_frontend_services=>gui_upload(
          EXPORTING
            filename            = iv_path
            filetype            = 'ASC'
          CHANGING
            data_tab            = rt_lines
          EXCEPTIONS
            file_open_error     = 1
            file_read_error     = 2
            no_batch            = 3
            gui_refuse_filetransfer = 4
            invalid_type        = 5
            no_authority        = 6
            unknown_error       = 7
            bad_data_format     = 8
            header_not_allowed  = 9
            separator_not_allowed = 10
            header_too_long     = 11
            unknown_dp_error    = 12
            access_denied       = 13
            dp_out_of_memory    = 14
            disk_full           = 15
            dp_timeout          = 16
            not_supported_by_gui = 17
            error_no_gui        = 18
            OTHERS              = 19 ).
      CATCH cx_root INTO DATA(lx_root).
        RAISE EXCEPTION TYPE zcx_mm_upload_invalid
          EXPORTING
            iv_detail = |GUI_UPLOAD failed: { lx_root->get_text( ) }|
            previous  = lx_root.
    ENDTRY.
    IF sy-subrc <> 0.
      RAISE EXCEPTION TYPE zcx_mm_upload_invalid
        EXPORTING
          iv_detail = |GUI_UPLOAD failed, sy-subrc = { sy-subrc }|.
    ENDIF.
  ENDMETHOD.

  METHOD read_server.
    require_path( iv_path ).
    OPEN DATASET iv_path FOR INPUT IN TEXT MODE ENCODING UTF-8.
    IF sy-subrc <> 0.
      RAISE EXCEPTION TYPE zcx_mm_upload_invalid
        EXPORTING
          iv_detail = |Cannot open server file { iv_path }|.
    ENDIF.
    DO.
      DATA(lv_line) = ``.
      READ DATASET iv_path INTO lv_line.
      IF sy-subrc <> 0.
        EXIT.
      ENDIF.
      APPEND lv_line TO rt_lines.
    ENDDO.
    CLOSE DATASET iv_path.
  ENDMETHOD.

  METHOD require_path.
    IF condense( iv_path ) IS INITIAL.
      RAISE EXCEPTION TYPE zcx_mm_upload_invalid
        EXPORTING
          iv_detail = 'File path is empty'.
    ENDIF.
  ENDMETHOD.

ENDCLASS.
