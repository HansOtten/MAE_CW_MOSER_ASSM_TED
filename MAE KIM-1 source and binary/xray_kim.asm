;
; X-RAY 2.0 for the CW Moser ASSM/TED on the KIM-1
;
; X-RAY for the SYM-1 with RAE, by Ralph Deane and Jack Brown, Saturn Software 1982
; KIM-1 version made from the listing of the SYM-1 version, December 2026
;
; Load the assembler ($2000-$4162) and X-RAY, and start X-RAY at NEW.COLD ($4180)
; X-RAY changes the assembler in memory: the prompt, the input routine and the
; default memory areas. After that $2000 and $2003 also start with X-RAY
;
; Set FIXED to 1 for the assembler with the fixes, 0 for the original assembler
; With the wrong value X-RAY goes back to the KIM monitor at once
;
; Build
;   ptasm -65 -b xray_kim.asm xray_kim.bin
;
; Differences with the SYM-1 version, marked with KIM in the source
;   all characters go through KIMIN and KIMOUT, KIMIN suppresses the hardware echo
;     with bit 0 of SBD, the method of Hans Otten
;   variables from $B0-$B5 and $FA-$FF to $A0-$AB: $B0-$B7 are the disk vectors and
;     the variables of the fast cassette routines, the KIM monitor uses $FA-$FF
;   ^S goes to the KIM monitor, G returns.  ^Y jumps to $0000, as in the assembler
;   no TA and SA commands, no HDE disk commands, no .CT patch
;   no printer driver, put yours at KIMPRT
;
FIXED       .EQU    1           ;1 = ASSEMBLER WITH FIXES, 0 = ORIGINAL
SHIFT       .EQU    FIXED*2     ;THE FIXES MOVE $222A-$2604 UP 2 BYTES
;
TOPMEM      .EQU    $6000       ;HIGH MEMORY
ORIGIN      .EQU    $4180       ;START OF PROGRAM, BEHIND THE ASSEMBLER
STEXT       .EQU    END.PGM     ;START OF TEXT FILE
ETEXT       .EQU    TOPMEM-$0C04 ;END OF TEXT FILE
SLABEL      .EQU    TOPMEM-$0C00 ;START LABELS
ELABEL      .EQU    TOPMEM-$0104 ;END OF LABELS
BUFFER      .EQU    TOPMEM-$0100 ;RELOCATING BUFFER
;
            .ORG    ORIGIN
;
; PAGE ZERO DEFINITIONS
;
CTROLYVEC   .EQU    $0000       ;USER CONTROL Y VECTOR
;
KCHAR       .EQU    $009D       ;KIM: CHARACTER, IN KIMIN AND KIMOUT
UPDFLG      .EQU    $009E       ;UPDATE LINE FLAG
YMAX        .EQU    $009F       ;LINE LENGTH REACHED
SCRATCH     .EQU    $00A0
LEN         .EQU    $00A1       ;PROTECTED POINTER
APP         .EQU    $00A2       ;APPEND FLAG
DIREC       .EQU    $00A3       ;DIRECTION OF SCROLL
EXFLG       .EQU    $00A4       ;EXECUTE FILE FLAG
NUMFLG      .EQU    $00A5       ;SKIP LINE# FLAG
EXPTR       .EQU    $00A6       ;POINTER IN THE EXECUTE FILE
CURNT       .EQU    $00A8       ;CURRENT LABEL POINTER
NXT.PTR     .EQU    $00AA       ;NEXT LABEL POINTER
;
SAVEYY      .EQU    $00C7       ;Y STORAGE AREA
PUREC       .EQU    $00C8       ;INPUT BUFFER LOCATION
PROC_ADDRS  .EQU    $00D1       ;NUMBER STORAGE FROM ASSM/TED
TPRES       .EQU    $00D3       ;PRESENT END OF TEXT
SCRATO      .EQU    $00DD       ;TEMPORARY STORAGE
;
;KIM-1
;
SBD         .EQU    $1742       ;TTY OUT IS BIT 0, 0 SUPPRESSES THE ECHO
KIMGETCH    .EQU    $1E5A       ;READ A CHARACTER, HARDWARE ECHO
KIMOUTCH    .EQU    $1EA0       ;PRINT A CHARACTER
KIMSTART    .EQU    $1C4F       ;KIM MONITOR
;
;ASSM/TED PAGE ONE VARIABLES
;
TXST        .EQU    $0100       ;START OF TEXT FILE
STST        .EQU    $0104       ;LABEL FILE ADDRESS
FIRST       .EQU    $0108       ;FIRST LINE#
LAST        .EQU    $010A       ;SECOND LINE#
INCBY       .EQU    $010C       ;INCREMENT FOR AUTO
HEX_DEC     .EQU    $0111       ;HEX/DECIMAL FLAG
AUTO        .EQU    $0115       ;AUTO LINE PROMPT FLAG
ADDPAD      .EQU    $011A       ;NUMBER OF CHARACTERS
PRINT_CTL   .EQU    $011F       ;HARD COPY FLAG
LINE_CNT    .EQU    $0120       ;CURRENT LINE COUNT
PAGE_NUM    .EQU    $0121       ;CURRENT PAGE NUMBER
CRT         .EQU    $0135       ;CRT BUFFER
;
;ASSM/TED ENTRY POINTS AND SUBROUTINES. NAME IN ITS SOURCE BEHIND THE ADDRESS
;
ASM.COLD    .EQU    $2010       ;COLDSTART    COLD ENTRY
RAE.HOT     .EQU    $205C       ;MONLOOP      WARM WITHOUT MESSAGE
BREAK       .EQU    $20A4       ;BREAK        TO KIM MONITOR, G CONTINUES
RAE.WARM    .EQU    $20AC       ;WARMSTRT     WARM ENTRY POINT
SET.F2      .EQU    $2212       ;FINDLNGE     FIND ADDRESS OF LINE
ASC.SP_DEC  .EQU    $22E4+SHIFT ;GETDECPARM   GET LINE #
ERROO       .EQU    $244C+SHIFT ;ERR.0+1      ERROR ROUTINE
NXT.FLD     .EQU    $250D+SHIFT ;NXTWORD      SKIP TO NEXT FIELD
PAS.SPCS    .EQU    $2510+SHIFT ;NXTLETTER    SKIP SPACES
PROMPT      .EQU    $25AD+SHIFT ;PROMPT       IN INLINE, READ A LINE
PR.LAB.S    .EQU    $3260       ;OPERTST      GET NUMBER VALUE
CRLF        .EQU    $33EA       ;OUTCR        CR LF
OUT.BYT     .EQU    $3402       ;OUTBYTE      OUTPUT A AS HEX BYTE
DEFAULTS    .EQU    $362C       ;DEFAULTS     DEFAULT MEMORY AREAS
TOG1        .EQU    $3C73       ;TSTDC4+15    TOGGLE MOTOR 1
TOGO        .EQU    $3C7E       ;TD0TGGL      TOGGLE MOTOR 0
INCHAR      .EQU    $3C89       ;INCHAR       READ CHARACTER
;
;CONTROL CHARACTERS
;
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
INTCHR      JMP     KIMIN       ;INPUT CHARACTER
TOUT        JMP     KIMOUT      ;OUTPUT CHARACTER
TTYOUT      JMP     KIMPRT      ;HARDCOPY OUTPUT
BEEP        JMP     KIMBEEP     ;BEEPER ROUTINE
;
KTMFLG      .BYTE   $01         ;1=TERMINAL WITH BACKSPACE 0=DUMB
;
;NEW COLD START
;
COLD        LDX     #$FF        ;INITIALIZE STACK
            TXS
            JSR     SETUP
            LDX     #$09        ;KIM: NEW DEFAULT VALUES
D.PARM1     LDA     D.TAB,X
            STA     DEFAULTS,X  ;IN THE ASSEMBLER
            DEX
            BPL     D.PARM1
            JSR     BEEP
            LDY     #$00
            STY     PRINT_CTL   ;MESSUB LOOKS AT IT
            JSR     MESSUB
            JMP     ASM.COLD
;
;NEW WARM START
;
WARM        LDX     #$FF
            TXS
            JSR     SETUP
            JMP     RAE.WARM
;
;KIM: CHANGE THE ASSEMBLER, IN PLACE OF THE SYM-1 VECTORS
;
SETUP       LDA     PROMPT      ;RIGHT ASSEMBLER VERSION?
            CMP     #$A9        ;LDA #, NOT CHANGED YET
            BEQ     SETUP1
            CMP     #$4C        ;JMP, CHANGED BEFORE
            BEQ     SETUP1
            JMP     KIMSTART    ;NO, SEE FIXED
SETUP1      LDA     #$4C        ;JMP PRMT.OT AT THE PROMPT
            STA     PROMPT
            LDA     #PRMT.OT&$FF
            STA     PROMPT+1
            LDA     #PRMT.OT/256
            STA     PROMPT+2
            LDA     #ASMIN&$FF  ;JSR ASMIN IN INCHAR
            STA     INCHAR+1
            LDA     #ASMIN/256
            STA     INCHAR+2
            LDA     #$00        ;CLEAR FLAGS
            STA     APP         ;NOT SCROLLING
            STA     EXFLG       ;NOT EXECUTE FILE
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
;KIM: READ A CHARACTER WITHOUT ECHO
;BIT 0 OF SBD IS 0 WHILE THE CHARACTER IS READ. KEEPS X AND Y, V = 0
;
KIMIN       TYA                 ;SAVE Y AND X
            PHA
            TXA
            PHA
            LDA     SBD         ;ECHO OFF
            AND     #$FE
            STA     SBD
            JSR     KIMGETCH
            STA     KCHAR
            LDA     SBD         ;ECHO ON
            ORA     #$01
            STA     SBD
KIMRET      PLA                 ;RESTORE X AND Y
            TAX
            PLA
            TAY
            LDA     KCHAR
            CLV                 ;BVC IS USED AS BRANCH ALWAYS
            RTS
;
;KIM: PRINT A. KEEPS A, X AND Y, V = 0
;
KIMOUT      STA     KCHAR
            TYA
            PHA
            TXA
            PHA
            LDA     KCHAR
            JSR     KIMOUTCH
            JMP     KIMRET
;
;KIM: BELL. A IS NOT 0 AFTERWARDS, DO.BS NEEDS THAT
;
KIMBEEP     LDA     #BEL
            JMP     KIMOUT
;
;KIM: ROOM FOR YOUR PRINTER ROUTINE, MUST KEEP A, X AND Y
;
KIMPRT      RTS
            NOP
            NOP
;
;KIM: INPUT OF THE ASSEMBLER ITSELF, CALLED BY INCHAR. ECHO AS BEFORE
;
ASMIN       LDA     EXFLG       ;FROM A FILE?
            BNE     ASMIN1
            JMP     KIMGETCH
ASMIN1      JSR     EXECT
            JMP     KIMOUT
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
;KIM: PROMPT OF THE ASSEMBLER COMES HERE
;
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
;THE ASSEMBLER'S OUTPUT.
;
ECHAR.VEC   LDX     PRINT_CTL   ;HARD COPY SET?
            BEQ     ECHAR.VEC1  ;BRANCH IF NOT
            JSR     TTYOUT
ECHAR.VEC1  JMP     TOUT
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
            CLV                 ;KIM: CRLF CHANGES V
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
            JMP     BREAK       ;KIM: G RETURNS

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
            JMP     CTROLYVEC   ;KIM: AS IN THE ASSEMBLER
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
            RTS                 ;LET ASSM/TED PROCESS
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
            .TEXT   "SO"        ;HYPERSORT
            .WORD   SORT
            .TEXT   "RE"        ;RESTORE FILE
            .WORD   RESTORE
;
; LEAVE ROOM FOR FIVE MORE COMMANDS
;
            .BYTE   $00,$00,$00,$00
            .BYTE   $00,$00,$00,$00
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
            BCS     NOCM        ;NO-LET ASSM/TED PROCESS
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
            JMP     NEW.HOT     ;RESTART ASSM/TED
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
TEXT        .TEXT   "X-RAY 2.0  BY  J. BROWN & R. DEANE"
            .BYTE   $0D,$0A
            .TEXT   "KIM-1 VERSION"
            .BYTE   $0D,$0A
            .TEXT   "COPYRIGHT 1982 SATURN SOFTWARE LIMITED"
            .BYTE   $0D,$0A,$00
;
END.PGM
            .END
