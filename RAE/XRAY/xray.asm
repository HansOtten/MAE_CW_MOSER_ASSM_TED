;           .LS
;
;***************************************
;**                                   **
;**  EXTENDED ENHANCEMENTS (XRAE)     **
;**  FOR SYNERTEK ASM/TED 1.0         **
;**                                   **
;**      COPYRIGHT (C) 1982           **
;**     SATURN SOFTWARE LIMITED       **
;**                                   **
;**        DISK FILE XRAY1            **
;**        FEBRUARY 17, 1982          **
;**                                   **
;***************************************
;
; CONDITIONAL ASSEMBLY CONTROL VARIABLE
; SET FODS EQUAL TO ONE FOR HDE DISK VERSION
; SET FODS EQUAL TO ZERO FOR CASSETTE VERSION
;
FODS        .EQU    $0001       ;SET FOR DISK VERSION
;
TOPMEM      .EQU    $6000       ;HIGH MEMORY
ORIGIN      .EQU    $200        ;START OF PROGRAM
STEXT       .EQU    END.PGM     ;START OF TEXT FILE
ETEXT       .EQU    TOPMEM-$2003 ;END OF TEXT FILE
SLABEL      .EQU    TOPMEM-$2000 ;START LABELS
ELABEL      .EQU    TOPMEM-$0103 ;END OF LABELS
BUFFER      .EQU    TOPMEM-$0100 ;RELOCATING BUFFER
;
            .ORG    ORIGIN
;           .OS
;           .CE
;
; HDE DISK EQUATES
;
#IF FODS == 1
EOT         .EQU    $00A8       ;END FODS FILE
TXBUF       .EQU    $7280       ;FODS TEXT BUFFER
SET2        .EQU    $7634       ;SELECT DRIVE 2
DSKRW       .EQU    $765D       ;DRIVE CONTROL
CMDINT      .EQU    $79B3       ;COMMAND INTERPRETER
FODBRK      .EQU    $7AF0       ;
DISCC.VEC   .EQU    $00EC       ;DISK COMMAND VECTOR
DISC1       .EQU    $00F0       ;DISK OUT VECTOR
DISC2       .EQU    $00F2       ;DISK IN VECTOR
#ENDIF
;
; PAGE ZERO DEFINITIONS
;
CTROLYVEC   .EQU    $0000       ;USER CONTROL Y VECTOR
USERVEC     .EQU    $0003       ;USER COMMAND VECTOR
;
EXPTR       .EQU    $00FA       ;START OF SCRATCH PAD AREA
UPDFLG      .EQU    $009E       ;UPDATE LINE FLAG
YMAX        .EQU    $009F       ;LINE LENGTH REACHED
SCRATCH     .EQU    $00B0
LEN         .EQU    $00B1       ;PROTECTED POINTER
APP         .EQU    $00B2       ;APPEND FLAG
DIREC       .EQU    $00B3       ;DIRECTION OF SCROLL
EXFLG       .EQU    $00B4       ;EXECUTE FILE FLAG
NUMFLG      .EQU    $00B5       ;SKIP LINE# FLAG
;
PRTVEC      .EQU    $00B6       ;USER PRINTER VECTOR
SAVEYY      .EQU    $00C7       ;Y STORAGE AREA
PUREC       .EQU    $00C8       ;INPUT BUFFER LOCATION
PROC_ADDRS  .EQU    $00D1       ;NUMBER STORAGE FROM RAE
TPRES       .EQU    $00D3       ;PRESENT END OF TEXT
ERRORS      .EQU    $00DB       ;NUMBER OF ERRORS
SCRATO      .EQU    $00DD       ;TEMPORARY STORAGE
SUP.OUT     .EQU    $00E3       ;SUPPRESS OUTPUT FLAG
DISCI       .EQU    $00EE       ;TAPE/DISK INPUT FLAG
DISCO       .EQU    $00EF       ;TAPE/DISK OUTPUT FLAG
DISCI.VEC   .EQU    $00F6       ;TAPE/DISK INPUT VECTOR
CURNT       .EQU    $00FC       ;CURRENT LABEL POINTER
NXT.PTR     .EQU    $00FE       ;NEXT LABEL POINTER
;
CRTI        .EQU    %10000000   ;CRT IN BIT
TTYI        .EQU    %01000000   ;TTY IN BIT
TTYO        .EQU    %00100000   ;TTY OUT BIT
CRTO        .EQU    %00010000   ;CRT OUT BIT
;
VIADRB      .EQU    $A000       ;DATA REGISTER
VIADDB      .EQU    $A002       ;DATA DIR REGISTER
HSBDRY      .EQU    $A632       ;HIGH SPEED BOUNDRY
TAPET1      .EQU    $A635       ;TAPE VALUE
TAPET2      .EQU    $A63C       ;TAPE VALUE
EAL         .EQU    $A64A       ;END ADDRESS
EAH         .EQU    $A64B
SAL         .EQU    $A64C       ;START ADDRESS
SAH         .EQU    $A64D
ID          .EQU    $A64E       ;ID NUMBER
TAPDEL      .EQU    $A630       ;TAPE DELAY
SDBYT       .EQU    $A651       ;SPEED BYTE
TECHO       .EQU    $A653       ;MON ECHO FLAG
TOUTFL      .EQU    $A654       ;TERM OUTPUT FLAG
INVEC       .EQU    $A660       ;TERMINAL INPUT LINK
OUTVEC      .EQU    $A663       ;TERMINAL OUTPUT LINK
UBRKVC      .EQU    $A676
;
;RAE PAGE ONE VARIABLES
;
TXST        .EQU    $0100       ;START OF TEXT FILE
TXEN        .EQU    $0102       ;END OF TEXT FILE
STST        .EQU    $0104       ;LABEL FILE ADDRESS
STEN        .EQU    $0106       ;END OF LABEL FILE
FIRST       .EQU    $0108       ;FIRST LINE#
LAST        .EQU    $010A       ;SECOND LINE#
INCBY       .EQU    $010C       ;INCREMENT FOR AUTO
MANU        .EQU    $010E       ;MANUSCRIPT FLAG
FORMAT      .EQU    $010F       ;FORMAT FLAG
FILE.NO     .EQU    $0110       ;CURRENT FILE NUMBER
HEX_DEC     .EQU    $0111       ;HEX/DECIMAL FLAG
PASS        .EQU    $0113       ;ASM PASS 1/2 FLAG
CON.TAPE    .EQU    $0114       ;.CT FLAG
AUTO        .EQU    $0115       ;AUTO LINE PROMPT FLAG
ADDPAD      .EQU    $011A       ;NUMBER OF CHARACTERS
PRINT_CTL   .EQU    $011F       ;HARD COPY FLAG
LINE_CNT    .EQU    $0120       ;CURRENT LINE COUNT
PAGE_NUM    .EQU    $0121       ;CURRENT PAGE NUMBER
TSTART      .EQU    $0124       ;TAPE START ADDRESS
CRT         .EQU    $0135       ;CRT BUFFER
;
;SUPER MON ROUTINES
;
USRENT      .EQU    $8035       ;USER ENTRY TO MON
SAVER       .EQU    $8188       ;SAVE REGS ON STACK
RESXAF      .EQU    $81B8       ;RESTORE ALL BUT R(A)
RESXF       .EQU    $81BE       ;RESTORE ALL BUT FLAGS
NIBASC      .EQU    $8309       ;
ACCESS      .EQU    $8B86       ;UNPROTECT SYS RAM
B.EEP       .EQU    $8972       ;BEEP THE BEEPER
SPACE       .EQU    $8342       ;SPACE SUBROUTINE
T.OUT       .EQU    $8AA0       ;OUTPUT BYTE TO TERM
INT.CHR     .EQU    $8A58       ;INPUT BYTE TO TERMINAL
GETCOM      .EQU    $80FF       ;MONITOR GET COMMAND
DISPAT      .EQU    $814A       ;DISPATCH COMMAND
ERMSG       .EQU    $8171       ;MONITOR ERROR ROUTINE
DUMPT       .EQU    $8E87       ;TAPE WRITE
;
;RAE ENTRY POINTS AND SUBROUTINES
;
ERROR       .EQU    $B00E       ;ERROR VECTOR
RAE.COLD    .EQU    $B04B       ;COLD ENTRY
RAE.HOT     .EQU    $B05E       ;RAE WARM WITHOUT MESSAGE
CL.TXT      .EQU    $B096       ;CLEAR TEXT FILE
RAE.WARM    .EQU    $B0AE       ;RAE WARM ENTRY POINT
PAS.SPCS    .EQU    $B502       ;SKIP SPACES
NXT.FLD     .EQU    $B4FF       ;SKIP TO NEXT FIELD
ERROO       .EQU    $B44E       ;ERROR ROUTINE
ASC.SP_DEC  .EQU    $B2E6       ;GET LINE #
SET.F2      .EQU    $B214       ;FIND ADDRESS OF LINE
OUT.BYT     .EQU    $E3E2       ;OUTPUT A AS HEX BYTE
CRT.IN      .EQU    $B5BB       ;OLD FILL BUFFER ROUTINE
CL.STAB     .EQU    $BF37       ;CLEAR SYMBOL TABLE
MRK.END     .EQU    $E05F       ;MARK END
PR.LAB.S    .EQU    $E24A       ;GET NUMBER VALUE
TAPE1.OFF   .EQU    $E318       ;TURN TAPE1 OFF
TAPE1.ON    .EQU    $E32A       ;TAPE 1 ON
CRLF        .EQU    $E3CA       ;RAE'S CR LF
TOG1        .EQU    $EC59       ;TOGGLE MOTOR 1
TOGO        .EQU    $EC64       ;TOGGLE MOTOR 0
TLOAD       .EQU    $EF68       ;ENTRY FOR TAPE LOAD
TAPE.FIN    .EQU    $EF80       ;TAPE FINISH
;
;CONTROL CHARACTERS
;
DEL         .EQU    $7F         ;DELETE CHARACTER
ALT         .EQU    $5F         ;ALTMODE DELETE
BKSL        .EQU    $5C         ;BACK SLASH FOR TTYOUT
BEL         .EQU    $07         ;BELL CHARACTER
BS          .EQU    $08         ;BACKSPACE
SPC         .EQU    $20         ;SPACE CHARACTER
;
;
;START OF SUPER TERMINAL CONTROL PATCH
;
;NOTE NEW STARTUP VECTORS
;
NEW.COLD    JMP     COLD        ;NEW STARTUP ROUTINE
NEW.WARM    JMP     WARM        ;NEW WARMUP ROUTINE
NEW.HOT     JMP     RAE.HOT     ;NO MESSAGE RETURN
INTCHR      JMP     INT.CHR     ;INPUT CHARACTER
TOUT        JMP     T.OUT       ;OUTPUT CHARACTER
TTYOUT      JMP     TTY.OUT     ;HARDCOPY OUTPUT
BEEP        JMP     B.EEP       ;BEEPER ROUTINE
;
;PRINTER/TERMINAL BAUD RATES
;
PBAUD       .BYTE   $06         ;VALUE FOR 2400 BAUD
KBAUD       .BYTE   $01         ;VALUE FOR 4800 BAUD
KTMFLG      .BYTE   $01         ;1=KTM 0=DUMB TERMINAL
;
;NEW COLD START
;
COLD        JSR     ACCESS      ;TO SYSTEM RAM
            LDX     #$FF        ;INITIALIZE STACK
            TXS
            INX                 ;R(X)=0
            STX     DISCO       ;RESET FLAGS
            STX     PASS        ;SET FOR PASS 1
            STX     SUP.OUT     ;ENABLE RAE'S ECHO
            STX     PRINT_CTL   ;HARD COPY CLEAR
            INX                 ;R(X)=1
            STX     DISCI       ;SET FOR .CT PATCH
;
            JSR     KTM.I_O     ;ASSUME 4800 BAUD KTM
            JSR     CAS.INIT    ;INITIALIZE 2ND CASSETTE
            JSR     SET.VEC     ;SET ALL VECTORS
            JSR     D.PARM      ;SET DEFAULT PARAMETERS
            LDX     #$00        ;REQ'D BY COLD
            LDA     #$01        ;TO SET FLAGS
            STA     LINE_CNT
            STA     PAGE_NUM
            STA     FORMAT
            STA     ERRORS
            STX     INCBY
            STX     INCBY+1
            STX     MANU
            LDA     #$0C
            JSR     TOUT
            JSR     BEEP
            LDY     #$00
            JSR     MESSUB
            JMP     RAE.COLD
;
;
;NEW WARM START
;
WARM        JSR     ACCESS      ;TO SYSTEM RAM
            JSR     CAS.INIT    ;INITIALIZE AUX CASSETTE
            JSR     SET.VEC     ;RESET ALL VECTORS
            JMP     RAE.WARM    ;OUR WARM ENTRY
;
;SUBROUTINE TO INITIALIZE SECOND CASSETTE
;
CAS.INIT    LDA     VIADDB      ;GET CURRENT STATE
            ORA     #$80        ;SET BIT 7
            STA     VIADDB      ;FOR OUTPUT
            JSR     TAPE1.OFF   ;NOW TURN IT OFF
            RTS
;
;SUBROUTINE TO INITIALIZE ALL VECTORS
;
SET.VEC     LDA     #$60        ;DISABLE USER CALL
            STA     USERVEC     ;BY SETTING AN RTS
            LDA     #$4C        ;SET JUMP FOR
            STA     CTROLYVEC   ;USER CONTROL Y
            STA     PRTVEC      ;USER PRINTER VECTOR
;
            LDX     #TTYOUT&$FF ;SET PRINT VECTOR
            LDA     #TTYOUT/256
            STX     PRTVEC+1
            STA     PRTVEC+2
;
            LDX     #CTROLY1&$FF ;SET USER CONTROL Y
            LDA     #CTROLY1/256 ;VECTOR
            STX     CTROLYVEC+1
            STA     CTROLYVEC+2
;
            JSR     RAE.I_O
;
            LDX     #CTLC.CHK&$FF
            LDA     #CTLC.CHK/256
            STX     UBRKVC
            STA     UBRKVC+1
;
            LDX     #CON.DSK&$FF
            LDA     #CON.DSK/256
            STX     DISCI.VEC
            STA     DISCI.VEC+1
;
            JSR     DSK.SET     ;SET DISK VECTORS
;
            LDA     #$00        ;CLEAR FLAGS
            STA     APP         ;NOT SCROLLING
            STA     EXFLG       ;NOT EXECUTE FILE
            RTS
;
;SUBROUTINE TO SET DEFAULT EXTENTS
;
D.PARM      LDX     #$07
D.PARM1     LDA     D.TAB,X     ;MOVE IN NEW
            STA     TXST,X      ;DEFAULT VALUES
            DEX
            BPL     D.PARM1
            LDA     D.TAB+$08
            STA     PUREC
            LDA     D.TAB+$09
            STA     PUREC+1
            INX                 ;R(X)=0
            JSR     CL.TXT      ;CLEAR TEXT FILE
            JSR     CL.STAB     ;CLEAR LABEL FILE
            JSR     MRK.END     ;SET END OF FILE
            RTS
;
;SET THE FOLLOWING TO YOUR OWN VALUES
;
D.TAB       .WORD   STEXT       ;START OF TEXT
            .WORD   ETEXT       ;END OF TEXT
            .WORD   SLABEL      ;START OF SYMBOLS
            .WORD   ELABEL      ;END OF SYMBOLS
            .WORD   BUFFER      ;BUFFER
;
;
;OUTPUT TO PRINTER
;
TTY.OUT     JSR     ACCESS      ;TO SYSTEM RAM
            PHA                 ;SAVE CHARACTER
            JSR     PRT.I_O     ;USING CURRENT LOOP
BUSY        LDA     VIADRB      ;PRINTER DTR HANGS
            AND     #$01        ;ON BIT ZERO
            BEQ     BUSY        ;WAIT TILL READY
            PLA                 ;RECOVER ACCUMULATOR
            PHA                 ;AND RESAVE IT ON STACK
            CMP     #BS         ;IS IT A BACKSPACE
            BNE     TTY1        ;JUMP IF NOT
            LDA     #BKSL       ;REPLACE WITH BACKSLASH
TTY1        JSR     TOUT        ;SENT CHARACTER
            JSR     KTM.I_O     ;RESET FOR TERMINAL
            PLA                 ;RESTORE CHARACTER
            RTS
;
;SUBROUTINE TO SET KTM I/O
;
KTM.I_O     LDA     #CRTI+CRTO  ;GET THE RIGHT BITS
            STA     TOUTFL      ;AND LET MON KNOW
            LDA     KBAUD       ;KTM BAUD RATE
            STA     SDBYT
            RTS
;
;SUBROUTINE TO SET PRINTER I/O
;
PRT.I_O     LDA     #TTYO
            STA     TOUTFL
            LDA     PBAUD
            STA     SDBYT
            RTS
;
;SUBROUTINE TO SET OUTPUT VECTOR SO THAT
;MONITOR WILL ECHO TO PRINTER IF TURNED ON
;
MON.I_O     JSR     ACCESS
            LDA     #$00
            STA     TECHO
            LDA     #ECHAR.VEC&$FF ;SET FOR MON
            STA     OUTVEC+1
            LDA     #ECHAR.VEC/256
            STA     OUTVEC+2
            LDA     #MGETCH&$FF
            STA     INVEC+1
            LDA     #MGETCH/256
            STA     INVEC+2
            RTS
;
;SUBROUTINE TO RESET I/O FOR RAE PATCH
;
RAE.I_O     JSR     ACCESS
            LDA     #$00
            STA     TECHO
            LDA     #CRTIN&$FF
            STA     INVEC+1
            LDA     #CRTIN/256
            STA     INVEC+2
            LDA     #WRT.HOOK&$FF
            STA     OUTVEC+1
            LDA     #WRT.HOOK/256
            STA     OUTVEC+2
            RTS
;
;
; CHARACTER FETCH FOR MONITOR SO PRINTER PATCH
; WORKS PROPERLY
;
MGETCH      JSR     SAVER
            JSR     GETCH
            JSR     OUTVEC
            JMP     RESXAF
;
;INPUT FROM KEYBOARD
;
GETCH       LDA     EXFLG       ;TEST EXECUTE FILE FLAG
            BEQ     GETCH1      ;NOT FROM FILE
            JMP     EXECT       ;GET CHAR FROM FILE
GETCH1      JSR     INTCHR      ;FROM KEYBOARD
            AND     #$7F
            RTS
;
;SUBROUTINE TO ECHO CONSOLE INPUT TO PRINTER
;WHEN HARD COPY IS SET AND ALSO TO MAKE
;KTM DELETE KEY CLEAN A CHARACTER OF THE SCREEN
;
CRTIN       JSR     GETCH       ;FETCH A CHARACTER
            CMP     #DEL        ;IF A DEL CHARACTER
            BNE     CRTIN1
            LDA     #BS         ;THEN REPLACE WITH BS
CRTIN1      CMP     #ALT        ;IF A ALT CHARACTER
            BNE     CRTIN2
            LDA     #BS         ;THEN REPLACE WITH BS
CRTIN2      LDX     PRINT_CTL   ;HARD COPY ACTIVE?
            BEQ     CRTIN3
            JSR     TTYOUT      ;IF SO SEND TO PRINTER
CRTIN3      RTS
;
;SUBROUTINE TO OUTPUT CHARACTER TO SCREEN
;A BACKSPACE WILL CLEAN CHARACTER OFF SCREEN
;
CRTOUT      CMP     #BS         ;REPLACE BACKSPACE
            BEQ     DO.BS
            CMP     #BEL
            BNE     SENDCHR
            JSR     BEEP
            BNE     SENDCHR
DO.BS       LDX     KTMFLG      ;TEST FOR DUMB
            BNE     NOBSL       ;NO
            LDA     #BKSL       ;OUTPUT BACKSLASH
            BNE     SENDCHR
NOBSL       JSR     TOUT
            LDA     #SPC
            JSR     SPACE
BCKSP       LDA     #BS
SENDCHR     JMP     TOUT
;
WRT.HOOK    CMP     #'>'        ;START OF NEW LINE?
            BEQ     CHK.STK     ;MAYBE - CHECK STACK
            JMP     CRTOUT
;
CHK.STK     TSX                 ;CHECK IF WE CAME
            LDA     TXST+9,X    ;FROM OLD BUFFER
            CMP     #(CRT.IN+6)/256 ;CHECK HI BYTE
            BNE     NOT.YET
            LDA     TXST+8,X
            CMP     #(CRT.IN+6)&$FF ;BETTER CHECK LO TOO
            BNE     NOT.YET
            JMP     NEW.CRT
;
NOT.YET     LDA     #'>'        ;REPLACE THE PROMPTER
            JMP     TOUT        ;AND SEND IT ALONG
;
NEW.CRT     LDX     #$08        ;PULL JUNK OFF STACK
FIX.STK     PLA
            DEX
            BPL     FIX.STK
PRMT.OT     LDA     AUTO        ;AUTO LINE PROMPTS?
            BNE     PRMT.OUT
            LDA     APP         ;CHECK IF SCROLLING
            BEQ     PRMT.OUT    ;HERE IF NOT
            JMP     PART2       ;OUTPUT NEXT LINE
PRMT.OUT    LDA     #'>'        ;RESEND THE PROMPT
            JSR     TOUT
            JMP     FILBUF
;
;THIS ROUTINE REQUIRED SO THAT PATCHING ROUTINE DOES
;DOES NOT EAT ITSELF AS WILL HAPPEN IF WE TRY TO USE
;RAE'S OR MON'S OUTPUT VECTORS.
;
ECHAR.VEC   LDX     PRINT_CTL   ;HARD COPY SET?
            BEQ     ECHAR.VEC1  ;BRANCH IF NOT
            JSR     TTYOUT
ECHAR.VEC1  JMP     TOUT
;
;           .CT XRAY2
;
;***************************************
;**                                   **
;**  EXTENDED ENHANCEMENTS (XRAE)     **
;**  FOR SYNERTEK ASM/TED 1.0         **
;**                                   **
;**      COPYRIGHT (C) 1982           **
;**     SATURN SOFTWARE LIMITED       **
;**                                   **
;**       DISK FILE XRAY2             **
;**       FEBRUARY 17, 1982           **
;**                                   **
;***************************************
;
;THIS IS THE ACTUAL START OF THE NEW FILL BUFFER ROUTINE
;IT IS ESSENTIALLY THE SAME AS THE ONE IN EXTENTED SYM
;BASIC AND THE ONE IN SYM-FORTH.
;

FILBUF      JSR     ZERBUF      ;CLEAR BUFFER

STBUFF      LDY     #$00        ;POINT TO START
            STY     YMAX
            STY     LEN
NEXCHR      CLV                 ;BRANCH ALWAYS FLAG

            JSR     GETCH
            CMP     #SPC        ;IF CONTROL CHAR
            BCC     CTROLA      ;THEN PROCESS IT
            JMP     CHAR.       ;ELSE PROCESS CHARACTER

CTROLA      CMP     #$01        ;SKIP TO START
            BNE     CTROLC      ;TRY FOR ^C
            CPY     LEN         ;IF ALREADY AT START
            BNE     BEEP11
            JMP     BEEP1
BEEP11      JSR     CRLFP
            JSR     KTA
            BVC     NEXCHR
KTA         LDA     KTMFLG
            BEQ     DUMA
CTROLA1     DEY                 ;BACK UP TO START
            JSR     BCKSPC
            CPY     LEN
            BNE     CTROLA1
            RTS
DUMA        JSR     CRLF
            LDY     LEN
            RTS
;
CTROLC      CMP     #$03        ;TURN OFF AUTO?
            BNE     CTROLH      ;TRY FOR BS
            LDX     #$00        ;GET A ZERO
            STX     INCBY
            STX     INCBY+1
            STX     AUTO
            JMP     NEW.HOT
;
CTROLH      CMP     #BS         ;BACK SPACE?
            BNE     CTROLI      ;NO
            LDX     KTMFLG      ;IGNORE IF DUMB SET
            BEQ     NEXCHR
            CPY     LEN         ;YES- AT START ALREADY?
            BNE     CTROLH1     ;DO A BACK SPACE
            JMP     CTROLZ1
CTROLH1     DEY                 ;FALL THROUGH WITH BS

CTROLI      CMP     #$09        ;HORZ TAB?
            BNE     CTROLJ      ;TRY FOR LINE FEED
            CPY     #$50        ;YES- AT END ALREADY?
            BCS     CTROLA+4    ;YES
            LDA     CRT,Y       ;NO- DUMP CHAR THEN
            BEQ     CTROLA+4    ;BUT NOT IF ITS A NULL
            INY
;
CTROLJ      CMP     #$0A        ;AUTO WITH STEP 1?
            BNE     CTRLU
            LDX     #$00
            STX     INCBY+1
            INX
            STX     INCBY
            STX     AUTO
            JMP     CTRLM
;
CTRLU       CMP     #$15        ;CONTROL-U ?
            BNE     CTRLD       ;NO
            LDA     #$01        ;SET DIRECTION TO UP
            STA     DIREC
            BNE     CTRLM       ;DO CRLF
;
CTRLD       CMP     #$04        ;CONTROL-D ?
            BNE     CTROLM      ;NO
            LDA     #$00        ;SET DIRECTION TO DOWN
            STA     DIREC
            BEQ     CTRLM
;
CTROLM      CMP     #$0D        ;RETURN?
            BNE     CTROLP      ;NO
CTRLM       CPY     LEN
            BNE     CTRM        ;NO
            LDA     APP         ;SCROLLING ?
            BEQ     CTRM        ;NO
            LDA     #$A0        ;INSERT BLANK
            STA     CRT,Y
            INY
CTRM        JSR     EEOF
            LDA     #SPC
            STA     CRT,Y
            INY
            STY     ADDPAD
CTLM.L      STA     CRT,Y
            INY
            CPY     #$55
            BNE     CTLM.L
            LDX     #$00        ;SET R(X) TO ZERO
            JMP     CMD.PR      ;PROCESS COMMANDS
;
BEEP1       JSR     BEEP
NEXCHR1     JMP     NEXCHR
;
CTROLP      CMP     #$10        ;TOGGLE PRINTER ON?
            BNE     CTROLS
            LDX     #$04        ;START ON LINE 4
            LDA     PRINT_CTL   ;GET CURRENT STATE
            BEQ     CTROLP1
            LDX     #$00
            STX     PAGE_NUM    ;ZERO PAGE COUNT
CTROLP1     STX     PRINT_CTL   ;SET NEW STATE
            STX     LINE_CNT    ;SET LINE COUNT
            BVC     NEXCHR1
;
CTROLS      CMP     #$13        ;MONITOR JUMP?
            BNE     CTROLT      ;NO
            JSR     MON.I_O     ;SET I/O FOR MONITOR
            JSR     USRENT
            JSR     RAE.I_O
            JMP     NEW.HOT

CTROLT      CMP     #$14        ;TOGGLE CASSETTE?
            BNE     CTROLX      ;NO
            JSR     GETCH
            CMP     #$30        ;CASSETE 0?
            BNE     CTROLT1     ;NO-
            JSR     TOGO        ;YES- DO IT TO IT
            BVC     NEXCHR1
CTROLT1     CMP     #$31        ;CASSETTE 1 THEN?
            BNE     BEEP1       ;NO BEEP THE OPERATOR
            JSR     TOG1        ;YES DO
            BVC     NEXCHR1
CTROLX      CMP     #$18        ;CANCEL LINE?
            BNE     CTROLY      ;NO
            LDX     #$00
            LDA     APP
            BEQ     CTROLXO
            STX     APP         ;CLEAR APPEND MODE
            STX     LEN
            JMP     CTRLM
CTROLXO     STX     LEN
            CPY     LEN
            BEQ     CTROLX1
            JSR     KTA
CTROLX1     JSR     EEOF
            JSR     CRLFP       ;ECHO IF PRINTER ON
            JMP     FILBUF
;
CTROLY      CMP     #$19        ;CONTROL Y?
            BNE     CTROLZ      ;NO
CTROLY1     JSR     MON.I_O     ;SET FOR MONITOR
            JSR     GETCOM+3
            JSR     DISPAT
            JSR     ERMSG
            JSR     RAE.I_O
            JMP     NEW.HOT
;
CTROLZ      CMP     #$1A        ;SKIP TO END?
            BNE     ESCAPE      ;NO
CTROLZ1     LDA     CRT,Y       ;YES
            BEQ     CTROLZ2
            JSR     ECHAR.VEC
            INY
            BVC     CTROLZ1
CTROLZ2     JSR     EEOF
            BVC     NEXCHR2

ESCAPE      CMP     #$1B        ;SKIP TO CHARACTER?
            BNE     ECHO        ;NO
            JSR     GETCH
            STA     SCRATCH
ESCAPE1     LDA     CRT,Y
            BEQ     CTROLZ2
            JSR     ECHAR.VEC
            INY
            CMP     SCRATCH
            BEQ     NEXCHR2
            CPY     #$50
            BCC     ESCAPE1
NEXCHR2     JMP     NEXCHR1

ECHO        CMP     #BS         ;CNTRL-H ?
            BEQ     ECHO1       ;ECHO IT
            CMP     #$02        ;CNTRL-B ?
            BEQ     ACCEPT1     ;BLANK LINE
            CMP     #SPC        ;PRINTABLE ?
            BCC     NEXCHR2     ;NO-IGNORE
ECHO1       JSR     ECHAR.VEC
            BVC     NEXCHR2

CHAR.       CMP     #$5F        ;DELETE?
            BEQ     DELETE
            CMP     #$7F        ;DELETE?
            BNE     ACCEPT

DELETE      CPY     LEN         ;ALREADY AT START?
            BEQ     BEEP2
            JSR     DELCHR
            JSR     MOVDWN
            BVC     NEXCHR2
BEEP2       JMP     BEEP1

ACCEPT      JSR     INSERT
            BVC     NEXCHR2
;
ACCEPT1     LDA     #$A0        ;INSERT BLANK
            JSR     INSERT
            JMP     CTRLM       ;DO CRLF
;
;
UPDATE      LDA     KTMFLG
            BEQ     UPDATE4
            STY     SCRATCH
UPDATE1     LDA     CRT,Y
            BNE     UPDATE2
            LDA     #SPC
UPDATE2     JSR     TOUT
            INY
            CPY     YMAX
            BCC     UPDATE1
UPDATE3     LDA     #BS
            JSR     TOUT
            DEY
            CPY     SCRATCH
            BNE     UPDATE3
UPDATE4     LDA     #$80
            STA     UPDFLG
            RTS
;
EEOF        LDA     KTMFLG
            BEQ     EEOF3
            STY     SCRATCH
EEOF1       LDA     #SPC
            JSR     TOUT
            INY
            CPY     YMAX        ;DON'T ERASE TOO MUCH!
            BCC     EEOF1
EEOF2       LDA     #BS
            JSR     TOUT
            DEY
            CPY     SCRATCH
            BNE     EEOF2
;
EEOF3       RTS

INSERT      PHA                 ;SAVE CHARACTER
            TYA                 ;SAVE Y TOO
            PHA
            LDX     #$01        ;FIND BUFFER END
INSERT1     LDA     CRT,Y
            BEQ     INSERT2
            INY
            INX
            BVC     INSERT1

INSERT2     CPY     YMAX
            BCC     INSERT20    ;UPDATE YMAX
            INY
            STY     YMAX        ;IF NECESSARY
            DEY
INSERT20    CPY     #$50        ;PASSED END?
            BCC     INSERT3     ;NOPE
            PLA                 ;YES- RESTORE AND BEEP
            TAY
            PLA
            JSR     BEEP
            BVC     INSERT4

INSERT3     LDA     CRT,Y
            INY
            STA     CRT,Y
            DEY
            DEY
            DEX
            BNE     INSERT3
            PLA
            TAY
            PLA
            STA     CRT,Y
            JSR     ECHAR.VEC
            INY
INSERT4     JSR     UPDATE
            RTS

MOVDWN      TYA
            PHA                 ;SAVE Y
MOVDWN1     LDA     CRT,Y
            BEQ     MOVDWN2
            DEY
            STA     CRT,Y
            INY
            INY
            BVC     MOVDWN1
MOVDWN2     DEY
            STA     CRT,Y
            PLA                 ;RESTORE Y
            TAY
            DEY
            JSR     UPDATE
            DEC     YMAX
            RTS
;
DELCHR      LDX     PRINT_CTL   ;ECHO BACK SL
            BEQ     DELCHR1
            LDA     #BKSL
            JSR     TTYOUT
DELCHR1     LDX     KTMFLG
            BNE     DELCR
            LDA     #BKSL
            JMP     TOUT
DELCR       JSR     BCKSPC
            LDA     #SPC
            JSR     TOUT
BCKSPC      LDA     #BS
            JMP     TOUT
;
;ECHO CRLF TO PRINTER IF PRINT_CTL IS SET
;
CRLFP       LDX     PRINT_CTL   ;IF PRINTER OFF
            BEQ     CRLFP1      ;THEN RETURN
            PHA                 ;SAVE R(A) ON STACK
            LDA     #$0D        ;ECHO CARRIAGE RETURN
            JSR     TTYOUT
            LDA     #$0A        ;ECHO LINE FEED
            JSR     TTYOUT
            PLA                 ;RESTORE R(A)
CRLFP1      RTS
;
;SUBROUTINE TO CLEAR INPUT BUFFER TO NULLS
;
ZERBUF      LDY     #$55
            LDA     #$00
ZERBUF1     STA     CRT,Y
            DEY
            BPL     ZERBUF1
            RTS
;
MESSUB      LDA     TEXT,Y
            BEQ     MESSUB1
            JSR     ECHAR.VEC
            INY
            BNE     MESSUB
MESSUB1     RTS
;
;           .CT XRAY3
;
;***************************************
;**                                   **
;**  EXTENDED ENHANCEMENTS (XRAE)     **
;**  FOR SYNERTEK ASM/TED 1.0         **
;**                                   **
;**      COPYRIGHT (C) 1982           **
;**     SATURN SOFTWARE LIMITED       **
;**                                   **
;**          DISK FILE XRAY3          **
;**          FEBRUARY 17,1982         **
;**                                   **
;***************************************
;
; THIS IS THE START OF THE NEW COMMAND PROCESSOR
;
CMD.PR      JSR     CRLF        ;DO CRLF
            LDA     AUTO        ;CHECK AUTO FLAG
            BNE     NOCM        ;INSERT IF SET
            LDA     APP
            BEQ     NXCO
            LDA     UPDFLG
            BNE     NOCM        ;INSERT IF SET
            JMP     PRMT.OT
NXCO        LDX     #$00
NXC         LDY     #$00        ;START OF LINE
            JSR     PAS.SPCS    ;SKIP SPACES
            CPY     #$50        ;LINE EMPTY ?
            BCS     NOCM        ;YES
            LDA     CMD,X       ;TEST AGAINST
            BEQ     NOCM        ;COMMAND TABLE
            CMP     CRT,Y
            BEQ     NXTLT
            ORA     #$20
            CMP     CRT,Y
            BNE     NXT.D
NXTLT       LDA     CRT+1,Y
            AND     #$DF
            CMP     CMD+1,X
            BEQ     FOUD
NXT.D       INX                 ;NEXT COMMAND
            INX
            INX
            INX
            BNE     NXC
NOCM        LDX     #$00        ;CAN'T FIND
            RTS                 ;LET RAE PROCESS
FOUD        LDA     CMD+2,X     ;GET ROUTINE ADDRESS
            .BYTE   $8D,SCRATO,$00 ;STA SCRATO, ABSOLUTE
            LDA     CMD+3,X
            .BYTE   $8D,SCRATO+1,$00 ;STA SCRATO+1, ABSOLUTE
            JSR     NXT.FLD     ;SKIP TO NEXT FIELD
            JMP     (SCRATO)    ;EXECUTE COMMAND
;
;COMMAND TABLE
;
CMD         .TEXT   "ED"        ;EDIT
            .WORD   EDIT
            .TEXT   "AD"        ;ADDRESS
            .WORD   ADR
            .TEXT   "AP"        ;APPEND
            .WORD   APPEND
            .TEXT   "EX"        ;EXECUTE
            .WORD   EXEC
            .TEXT   "FL"        ;FILE
            .WORD   FILE
            .TEXT   "TA"        ;TAPE SPEED
            .WORD   TAPE
            .TEXT   "SO"        ;HYPERSORT
            .WORD   SORT
            .TEXT   "SA"        ;SAVE
            .WORD   SAVE
            .TEXT   "RE"        ;RESTORE FILE
            .WORD   RESTORE
;
; LEAVE ROOM FOR THREE MORE COMMANDS
;
            .BYTE   $00,$00,$00,$00
            .BYTE   $00,$00,$00,$00
            .BYTE   $00,$00,$00,$00
            .BYTE   $00         ;END OF TABLE
;
EDERR       LDA     #$ED        ;ERROR IN COMMAND
            JMP     ERROO
;
EDIT        LDA     CRT,Y       ;TEST FOR LINE #
            CMP     #$30
            BCC     NOCM        ;NO
            CMP     #$3A
            BCS     NOCM        ;NO-LET RAE PROCESS
EDIT1       LDX     #$08
            JSR     ASC.SP_DEC  ;GET LINE #
            JSR     SET.F2      ;GET LINE ADDRESS
            BEQ     TOLAR       ;NOT IN FILE
            BCS     TOLAR       ;NO IN FILE
            JSR     ZERBUF      ;CLEAR BUFFER
            LDX     #$00
            LDA     FIRST+1     ;PUT LINE # INTO
            JSR     NUM.BUF     ;BUFFER
            LDA     FIRST
            JSR     NUM.BUF
            LDY     #$02
NEW.CR      LDA     (SCRATO),Y  ;MOVE LINE
            BMI     ENDLN       ;TO BUFFER
            STA     CRT,X
            INX
            INY
            BNE     NEW.CR
ENDLN       AND     #$7F
            STA     CRT,X
            LDA     #$04        ;PROTECT LINE #
            STA     LEN
            INY
            INY
            INY
            INY
            INY
            STY     YMAX
            LDY     #$00
            STY     UPDFLG
            STY     AUTO        ;CLEAR AUTO MODE
            STY     INCBY
            STY     INCBY+1
DO.NUM      LDA     CRT,Y
            JSR     ECHAR.VEC
            INY
            CPY     LEN
            BCC     DO.NUM
            LDA     #']'
            JSR     ECHAR.VEC
            CLV
            JMP     CTROLZ1     ;START TO EDIT
;
TOLAR       LDA     #$00        ;CLEAR SCROLLING
            STA     APP
            JMP     PRMT.OT     ;IGNORE COMMAND
;
NUM.BUF     PHA                 ;INSERT LINE #
            LSR     A           ;INTO BUFFER
            LSR     A
            LSR     A
            LSR     A
            ORA     #$30
            STA     CRT,X
            INX
            PLA
            AND     #$0F
            ORA     #$30
            STA     CRT,X
            INX
            RTS
;
ADR         LDX     #$08
            JSR     ASC.SP_DEC  ;GET LINE #
            LDA     #$FF
            STA     LAST+1
            JSR     SET.F2      ;GET LINE ADDRESS
            BEQ     NOFUD       ;NOT THERE
            BCS     NOFUD       ;NOT THERE
            LDA     SCRATO+1    ;PRINT ADDRESS
            JSR     OUT.BYT
            LDA     SCRATO
            JSR     OUT.BYT
NOFUD       JSR     CRLF
            JMP     PRMT.OT
;
APPEND      LDA     #$01        ;SET APPEND FLAG
            STA     APP
            STA     DIREC       ;DIRECTION IS UP
            LDA     CRT,Y       ;TEST FOR LINE #
            CMP     #$30
            BCC     APERR       ;NO
            CMP     #$3A
            BCS     APERR       ;NO
            JMP     EDIT1       ;EDIT LINE
APERR       LDA     #$00
            STA     APP
            JMP     EDERR
;
PART2       JSR     ZERBUF      ;CLEAR BUFFER
            LDA     AUTO        ;TEST FOR AUTO MODE
            BEQ     PART3       ;NO
            JMP     FILBUF      ;CONTINUE IN AUTO MODE
PART3       LDA     DIREC
            BEQ     DOWN        ;DOWN
            LDY     #$00
            LDA     UPDFLG
            BEQ     ANO1
ANO         LDA     (SCRATO),Y
            CMP     #$A0        ;TEST END OF LINE
            BCS     NEXT        ;YES
ANO1        INC     SCRATO      ;NEXT CHAR
            BNE     ANO
            INC     SCRATO+1
            BNE     ANO
NEXT        LDY     #$02        ;LINE # INTO
            LDA     #$00
            STA     UPDFLG
NEXT1       LDX     #$00        ;BUFFER
            LDA     (SCRATO),Y
            JSR     NUM.BUF     ;HIGH BYTE
            DEY
            LDA     (SCRATO),Y
            JSR     NUM.BUF     ;LOW BYTE
            INY                 ;START OF TEXT
            INY
            LDA     (SCRATO),Y  ;TEST END OF FILE
            BEQ     END.FIL     ;YES
            JMP     NEW.CR      ;EDIT LINE
END.FIL     LDA     #$00        ;STOP SCROLLING
            STA     APP
            JMP     FILBUF      ;INPUT FROM KEYBOARD
DOWN        JSR     FIL.BOT     ;TEST BOTTOM OF FILE
            BEQ     END.FIL     ;YES
            LDA     #$02
            STA     LEN
SUBL        SEC
            LDA     SCRATO
            SBC     LEN         ;NEXT CHAR DOWN
            STA     SCRATO
            BCS     TSTL
            DEC     SCRATO+1
TSTL        LDA     #$01
            STA     LEN
            LDY     #$01
            JSR     FIL.BOT     ;START OF FILE ?
            BEQ     NEXT1       ;YES
            LDY     #$00
            LDA     (SCRATO),Y  ;START OF LINE ?
            CMP     #$A0
            BCC     SUBL        ;NO
            JMP     NEXT        ;EDIT LINE
;
FIL.BOT     LDA     SCRATO+1    ;TEST FOR START
            CMP     TXST+1      ;OF FILE
            BNE     LARG
            LDA     SCRATO
            CMP     TXST
LARG        RTS
;
EXEC        JSR     GET.N       ;GET ADDRESS
            LDA     #$01        ;SET EXECUTE FLAG
            STA     EXFLG
            STA     NUMFLG
            LDA     PROC_ADDRS  ;SET START OF FILE
            STA     EXPTR
            LDA     PROC_ADDRS+1
            STA     EXPTR+1
            JMP     PRMT.OT     ;FETCH CHARACTERS
;
EXECT       STY     SAVEYY
            LDA     NUMFLG      ;LINE # TO SKIP ?
            BEQ     NOSKP       ;NO
            CLC
            LDA     EXPTR       ;SKIP LINE #
            ADC     #$02
            STA     EXPTR
            BCC     GETCR
            INC     EXPTR+1
GETCR       LDA     #$00        ;CLEAR FLAG
            STA     NUMFLG
            LDA     #$0D        ;END OF LINE
            RTS
NOSKP       LDY     #$00
            LDA     (EXPTR),Y   ;GET NEXT CHAR
            BEQ     FINEX       ;END OF FILE
            BPL     NOED        ;NOT END OF LINE
            INC     NUMFLG      ;SET FLAG
NOED        AND     #$7F
            INC     EXPTR       ;NEXT CHAR POINTER
            BNE     RTSE
            INC     EXPTR+1
RTSE        LDY     SAVEYY
            RTS
FINEX       LDA     #$00        ;CLEAR EXECUTE FLAG
            STA     EXFLG
            JMP     NEW.HOT     ;RESTART RAE
;
GET.N       LDX     #$00        ;HEX MODE
            CPY     #$50        ;END OF LINE ?
            BCS     N.PAR       ;YES
            STX     HEX_DEC
            JMP     PR.LAB.S    ;GET NUMBER
N.PAR       JMP     EDERR
;
RESTORE     LDA     TXST
            STA     PROC_ADDRS
            LDA     TXST+1
            STA     PROC_ADDRS+1
            LDY     #$02
            LDA     (PROC_ADDRS),Y
            BNE     NXTL1
            LDA     #$A0
            STA     (PROC_ADDRS),Y
            BNE     NXTL1
;
FILE        JSR     GET.N       ;GET ADDRESS
            LDA     PROC_ADDRS  ;SET FILE START
            STA     TXST
            LDA     PROC_ADDRS+1
            STA     TXST+1
            JMP     NXTL1
NXTL        JSR     IPADDS
            JSR     IPADDS
NXTL2       JSR     IPADDS
NXTL1       LDY     #$02
            LDA     (PROC_ADDRS),Y
            BEQ     ENDFIL
            BMI     NXTL
            BPL     NXTL2
;
IPADDS      INC     PROC_ADDRS
            BNE     IPADDS1
            INC     PROC_ADDRS+1
IPADDS1     RTS
;
ENDFIL      LDA     PROC_ADDRS  ;SET FILE END
            STA     TPRES
            LDA     PROC_ADDRS+1
            STA     TPRES+1
            JMP     RAE.WARM    ;OUTPUT FILE INFO
;
TAPE        CPY     #$50        ;NO PARAMETERS ?
            BCS     TERR        ;YES
            JSR     ACCESS
            LDA     CRT,Y
            CMP     #$31        ; 1 ?
            BEQ     SPD1        ;YES
            CMP     #$32        ; 2 ?
            BEQ     SPD2        ;YES
TERR        JMP     EDERR
SPD1        LDA     #$46        ;SET TO SYM x 1 SPEED
            LDX     #$33
            LDY     #$5A
STORE       STA     HSBDRY
            STX     TAPET1
            STY     TAPET2
            JMP     PRMT.OT
SPD2        LDA     #$23        ;SET TO SYM x 2 SPEED
            LDX     #$19
            LDY     #$2D
            BNE     STORE
;
SORT        LDX     #$00        ;CLEAR EXCH FLAG
            LDA     STST        ;START AT BEGINNING
            STA     NXT.PTR
            LDA     STST+1
            STA     NXT.PTR+1
            LDY     #$02        ;TEST FOR EMPTY
            LDA     (NXT.PTR),Y
            BEQ     SORT.EXIT   ;YES
NXT.LABEL   LDA     NXT.PTR     ;MAKE NEXT LABEL
            STA     CURNT       ;CURRENT LABEL
            LDA     NXT.PTR+1
            STA     CURNT+1
            LDY     #$01        ;FIND NEXT LABEL
FIND.NXT    INY
            LDA     (CURNT),Y
            BPL     FIND.NXT
            JSR     CALC.NXT    ;CHECK FOR END OF FILE
            LDY     #$02
            LDA     (NXT.PTR),Y
            BNE     COMPARE1
            TXA                 ;TEST FOR NEXT PASS
            BNE     SORT        ;YES
SORT.EXIT   JMP     PRMT.OT
COMPARE     INY                 ;COMPARE CURRENT LABEL
COMPARE1    LDA     (CURNT),Y   ;WITH NEXT LABEL
            EOR     (NXT.PTR),Y ;AND EXCHANGE IF
            BMI     END.LABEL   ;NECESSARY
            LDA     (NXT.PTR),Y
            CMP     (CURNT),Y
            BCC     EXCHANGE
            BNE     NXT.LABEL
            BEQ     COMPARE
END.LABEL   LDA     (NXT.PTR),Y ;END OF LABEL
            BPL     END.CURNT
            AND     #$7F        ;END OF NEXT LABEL
            CMP     (CURNT),Y
            BEQ     EXCHANGE
            BCC     EXCHANGE
            BCS     NXT.LABEL
END.CURNT   ORA     #$80        ;END OF CURRENT LABEL
            CMP     (CURNT),Y
            BEQ     NXT.LABEL
            BCS     NXT.LABEL
EXCHANGE    LDY     #$00        ;EXCHANGE LABELS
            LDA     (CURNT),Y
            STA     (PUREC),Y
            INY
            LDA     (CURNT),Y
            STA     (PUREC),Y
CL1         INY
            LDA     (CURNT),Y
            STA     (PUREC),Y
            BPL     CL1
            LDY     #$00
            LDA     (NXT.PTR),Y
            STA     (CURNT),Y
            INY
            LDA     (NXT.PTR),Y
            STA     (CURNT),Y
CL2         INY
            LDA     (NXT.PTR),Y
            STA     (CURNT),Y
            BPL     CL2
            JSR     CALC.NXT
            LDY     #$00
            LDA     (PUREC),Y
            STA     (NXT.PTR),Y
            INY
            LDA     (PUREC),Y
            STA     (NXT.PTR),Y
CL3         INY
            LDA     (PUREC),Y
            STA     (NXT.PTR),Y
            BPL     CL3
            INX                 ;SET EXCH FLAG
            BNE     NXT.LAB
            INX
NXT.LAB     JMP     NXT.LABEL
CALC.NXT    TYA                 ;CALCULATE VALUE OF
            SEC                 ;NEXT POINTER FROM VALUE
            ADC     CURNT       ;OF CURRENT POINTER
            STA     NXT.PTR     ;AND Y
            LDA     CURNT+1
            ADC     #$00
            STA     NXT.PTR+1
            RTS
;
SAVE        JSR     ACCESS
            JSR     GET.N       ;GET ID
            LDA     PROC_ADDRS
            STA     ID
            JSR     PAS.SPCS
            JSR     GET.N       ;GET ADDR1
            LDA     PROC_ADDRS
            STA     SAL
            LDA     PROC_ADDRS+1
            STA     SAH
            JSR     PAS.SPCS
            JSR     GET.N       ;GET ADDR2
            LDA     PROC_ADDRS
            STA     EAL
            LDA     PROC_ADDRS+1
            STA     EAH
            LDA     #$04
            STA     TAPDEL      ;SET DELAY
            LDY     #$80
            JSR     DUMPT       ;WRITE TO TAPE
            JMP     PRMT.OT
;
TEXT        .TEXT   "X-RAY 2.0  BY  J. BROWN & R. DEANE"
            .BYTE   $0D,$0A,$0A,$0A
            .TEXT   "COPYRIGHT 1982 SATURN SOFTWARE LIMITED"
            .BYTE   $0D,$0A,$0A,$00
;
;           .CT XRAY4
;
;***************************************
;**                                   **
;**  EXTENDED ENHANCEMENTS (XRAE)     **
;**  FOR SYNERTEK ASM/TED 1.0         **
;**                                   **
;**      COPYRIGHT (C) 1982           **
;**     SATURN SOFTWARE LIMITED       **
;**                                   **
;**       DISK FILE XRAY4             **
;**       FEBRUARY 17, 1982           **
;**                                   **
;***************************************
;
; CTLC.CHK is entered whenever a BRK instruction occurs.
; If the break was due to a CTRL-C in RAE we exit to
; SUPERMON, otherwise it must have come from FODS, so
; we stay in RAE.

CTLC.CHK    TSX
            LDA     $103,X      ;GET PC,HIGH
            CMP     #$B0        ;BRK FROM RAE?
            BNE     CTLC.CHK1   ;NO, SO STAY IN RAE
            JMP     CTROLS+4    ;EXIT TO MONITOR
#IF FODS == 0
CTLC.CHK1   JMP     CTROLS+$0A
#ENDIF
#IF FODS == 1
CTLC.CHK1   JMP     EN4
#ENDIF
;
; SET DISK VECTORS, TAPE VERSION VECTORS THROUGH
; HERE BUT DOES NOTHING.
;
#IF FODS == 0
DSK.SET     RTS
            NOP
            NOP
#ENDIF
#IF FODS == 1
DSK.SET     JMP     SET.EM
#ENDIF
;
; THIS IS THE COMMON .CT PATCH VECTOR
;
#IF FODS == 0
CON.DSK     JMP     TAPE.DD
#ENDIF
#IF FODS == 1
CON.DSK     JMP     CON.DSK1
#ENDIF
;
TAPE.DD     JSR     TAPE1.ON    ;TURN TAPE BACK ON
            LDA     #0
            STA     FILE.NO
            JMP     TLOAD
;
; THIS ROUTINE SETS RAE'S ENter LOad and DCommand VECTORS
;
#IF FODS == 1
;
SET.EM      LDX     #ENTER&$FF
            LDA     #ENTER/256
            STX     DISC1
            STA     DISC1+1
;
            LDX     #LOAD&$FF
            LDA     #LOAD/256
            STX     DISC2
            STA     DISC2+1
;
            LDX     #DISK.CMD&$FF
            LDA     #DISK.CMD/256
            STX     DISCC.VEC
            STA     DISCC.VEC+1
;
            JMP     RST.DSK     ; RESET DRIVES
;
;
; START OF DISK INTERFACE
;
; ENTER is the entry point on an ENTER command. All RAE
; disk files are prefaced with an ":". An error code of
; 30 means no filename was supplied.


ENTER       CPY     #$50        ;IF Y=50 FILENAME IS MISSING
            BNE     EN1         ;Y POINTS AT FILENAME
            LDX     #$30        ;ERR 30=NO FILENAME
            JMP     (ERROR)     ;PRINT ERROR MESSAGE

EN1         LDX     #0
            STX     DISCO       ;RE-ENABLE TAPE OUTPUT

; Build command string: ENT $s.adr$e.adr=:name
; Put it in FODS buffer and let FODS do the work

EN2         LDA     SAVE.D,X    ;GET NEXT CMD CHARACTER
            BEQ     EN3         ;ARE WE DONE?
            STA     TXBUF,X     ;MOVE TO FODS BUFFER
            INX
            BNE     EN2
EN3         JSR     DRIVE_      ;CHECK FOR DRIVE#
            JSR     RAE.STR     ;TELL FODS WHERE FILE STARTS
            LDA     #'$'
            STA     TXBUF,X
            INX
            JSR     RAE.END     ;TELL FODS WHERE FILE ENDS
            JSR     NAM.CMD     ;GO PUT NAME IN AND DO CMD

EN4         JSR     RST.DSK
            JSR     RAE.I_O
            JMP     RAE.HOT     ;AND GO BACK TO RAE


; LOAD is the entry point on a LOAD command. The file
; specified is down-loaded into the current text file.
; If the file exceeds the current text file boundary an
; error 31 results. The entire file has been brought
; in, but the upper limit should be set to accommodate
; the whole file before preceding. If the filename is
; preceded with a "+" the file will be appended to the
; current file. If no filename is specified, an error
; 30 results.

LOAD        CPY     #$50
            BNE     LO1         ;Y POINTS AT FILENAME
            LDX     #$30        ;ERR 30=NO FILENAME
            JMP     (ERROR)     ;PRINT ERROR MESSAGE

LO1         JSR     DSK.LOD     ;BRING IN FILE

            CMP     TXEN+1      ;TEST FOR
            BCC     EN4         ;TEXT FILE
            BNE     LO6         ;OVERFLOW
            LDA     TXEN        ;HIGH BYTES EQUAL,
            CMP     TPRES       ;SO MUST TEST
            BCS     EN4         ;LOW BYTES

LO6         JSR     RST.DSK
            JSR     RAE.I_O
            LDX     #$31        ;ERR 31=OVERFLOW OF THE
            JMP     (ERROR)     ;TEXT FILE ON DISK LOAD


; Build command string: LOD $s.adr=:name
; Put it in FODS buffer and let FODS do the work

DSK.LOD     LDA     LOD,X       ;GET NEXT CMD CHARACTER
            BEQ     LO3         ;ARE WE DONE?
            STA     TXBUF,X     ;MOVE TO FODS BUFFER
            INX
            BNE     DSK.LOD
LO3         JSR     DRIVE_      ;CHECK FOR DRIVE#
            LDA     CRT,Y       ;GET 1ST CHARACTER IN NAME STRING
            CMP     #'+'        ;IS IT TO BE APPENDED?
            BNE     LO4         ;IF NOT, SKIP
            INY                 ;BYPASS THE "+"
            JSR     RAE.END     ;TELL FODS WHERE ATTACH POINT IS
            BNE     LO5
LO4         JSR     RAE.STR     ;TELL FODS WHERE TO BEGIN FILE
LO5         JSR     NAM.CMD     ;GO PUT IN NAME AND DO CMD

; Set EOT pointer and test for overflow

            LDA     #0
            LDY     #2
            STA     (EOT),Y     ;FLAG EOT FOR RAE
            LDA     EOT         ;TELL RAE
            STA     TPRES       ;WHERE THE
            LDA     EOT+1       ;END OF THE
            STA     TPRES+1     ;FILE IS
            RTS


; DISK.CMD is the entry point on a DC command. If no
; command string is supplied an error 32 results.

DISK.CMD    CPY     #$50
            BNE     DC1         ;Y POINTS AT COMMAND STRING
            LDX     #$32        ;ERR 32=NO COMMAND STRING
            JMP     (ERROR)     ;PRINT ERROR MESSAGE

DC1         LDX     #0
DC2         LDA     CRT,Y       ;GET NEXT CMD CHARACTER
            STA     TXBUF,X     ;PUT IT IN FODS BUFFER
            INX
            INY
            CMP     #$20        ;IS IT A BLANK?
            BNE     DC2         ;NO, KEEP GOING
            LDA     CRT,Y       ;GET CHARACTER AFTER SPACE
            CMP     #$20        ;ANOTHER ONE?
            BNE     DC2         ;NOPE, STILL MORE
            LDA     #$D         ;PUT IN THE <CR>
            STA     TXBUF-1,X
            JSR     MON.I_O
            JSR     CMDINT      ;LET FODS DEAL WITH IT
DC3         JMP     EN4         ;GO FINISH UP


CON.DSK1    JSR     TAPE1.OFF
            LDA     CON.TAPE
            CMP     #$F
            BNE     TAPE.D      ;REALLY A TAPE CALL

            LDA     TSTART+1
            CMP     #1
            BNE     CT.OUT      ;IGNORE 2ND CALL
            JSR     SAVER
            LDY     #$F
NAM.CHK     LDA     CRT,Y
            CMP     #$3B
            BEQ     TAPE.D      ;LINE COMMENT - IGNORE IT
            CMP     #$20
            BNE     NAM.FND     ;WE FOUND A FILE NAME
            INY
            CPY     #$50
            BNE     NAM.CHK
TAPE.D      JMP     TAPE.DD


NAM.FND     JSR     DSK.LOD
            JSR     RAE.I_O
CT.OUT      JSR     RST.DSK
            CLC
            JMP     TAPE.FIN



; RESET DRIVES OFF AND DEFAULT TO DRIVE 2

RST.DSK     LDA     #$20        ;DRIVES OFF CODE
            JSR     DSKRW       ;GO TURN 'EM OFF
            JSR     SET2        ;DEFAULT IS DRIVE 2
            RTS


; CONVERT A TO 2 HEX DIGITS & PUT 'EM IN TXBUF

HEX.ASC     PHA
            LSR     A
            LSR     A
            LSR     A
            LSR     A
            JSR     NIBASC
            STA     TXBUF,X
            INX
            PLA
            JSR     NIBASC
            STA     TXBUF,X
            INX
            RTS


; PUT NAME IN FODS BUFFER & PASS COMMAND TO FODS

NAM.CMD     LDA     #'='
            STA     TXBUF,X
            INX
            LDA     #':'        ;ALL RAE FILES BEGIN WITH ":"
            STA     TXBUF,X
MOV.NAM     LDA     CRT,Y       ;MOVE FILENAME INTO FODS BUFFER
            INX
            INY
            STA     TXBUF,X
            CMP     #$20
            BNE     MOV.NAM
            LDA     #$D
            STA     TXBUF,X     ;PUT IN A <CR>
            JSR     MON.I_O
            JMP     CMDINT      ;AND LET FODS FIGURE IT OUT


; TELL FODS WHERE RAE TEXT AREA BEGINS

RAE.STR     LDA     TXST+1      ;CONVERT RAE
            JSR     HEX.ASC     ;START ADDRESS
            LDA     TXST        ;TO ASCII
            JSR     HEX.ASC     ;AND PUT IN FODS BUFFER
            RTS


; TELL FODS WHERE RAE TEXT AREA ENDS

RAE.END     LDA     TPRES+1     ;CONVERT RAE
            JSR     HEX.ASC     ;END ADDRESS
            LDA     TPRES       ;TO ASCII
            JSR     HEX.ASC     ;AND PUT IN FODS BUFFER
            RTS
;
SAVE.D      .TEXT   "ENT $"
            .BYTE   $00
LOD         .TEXT   "LOD $"
            .BYTE   $00
;
DRIVE_      LDA     CRT,Y       ;DRIVE# ?
            CMP     #$31        ; 1 ?
            BEQ     DRIV        ;YES
            CMP     #$32        ; 2 ?
            BEQ     DRIV        ;YES
NODRIV      RTS
DRIV        LDA     CRT+1,Y     ;FOLLOWED BY A
            CMP     #$20        ;SPACE ?
            BNE     NODRIV      ;NO-NOT DRIVE#
            DEX
            LDA     CRT,Y
            STA     TXBUF,X     ;ADD NUMBER
            INX
            LDA     #'/'        ;AND '/'
            STA     TXBUF,X
            INX
            LDA     #'$'        ;PLUS '$'
            STA     TXBUF,X
            INX
            JMP     NXT.FLD     ;SKIP TO NAME
#ENDIF
;
END.PGM
            .END
