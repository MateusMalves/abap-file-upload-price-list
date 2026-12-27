*&---------------------------------------------------------------------*
*& Class ZCX_MM_UPLOAD_INVALID
*&---------------------------------------------------------------------*
*& File-level failure that prevents even starting validation:
*& unreadable file, empty path. Line-level problems are NOT
*& exceptions - they are data, collected per line by the parser
*& and the validator so the user fixes the whole file in one pass
*& instead of one error per upload attempt.
*&---------------------------------------------------------------------*
CLASS zcx_mm_upload_invalid DEFINITION
  PUBLIC
  INHERITING FROM cx_static_check
  CREATE PUBLIC.

  PUBLIC SECTION.
    DATA mv_detail TYPE string READ-ONLY.

    METHODS constructor
      IMPORTING
        iv_detail TYPE string OPTIONAL
        previous  TYPE REF TO cx_root OPTIONAL.

ENDCLASS.


CLASS zcx_mm_upload_invalid IMPLEMENTATION.

  METHOD constructor.
    super->constructor( previous = previous ).
    mv_detail = iv_detail.
  ENDMETHOD.

ENDCLASS.
