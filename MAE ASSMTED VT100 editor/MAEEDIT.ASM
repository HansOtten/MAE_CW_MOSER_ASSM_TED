;*****************************************************************
;
; MAEEDIT - CW Moser MAE ASSM/TED for the KIM-1 with the full
;           screen editor KIMEDIT, VT100, 80 x 24
;
; Load at $2000, start from the KIM monitor, TTY mode:
;   $2000  cold start, the text area is made empty
;   $2003  warm start, the text in the text area is kept
;   $2010  Fast Cassette load, $2013 save, for use from the monitor
;
; Made from cwmoser_assmted_fixed.asm and KIMEDIT.ASM
; - EDIT starts the full screen editor, EDIT n at line n, ^Q goes
;   back to the > prompt. The commands of the line editor are gone:
;   AUTO COPY DELETE FIND MOVE NUMBER and lines with a number
; - the text in memory is plain text: each line ends with CR, $00
;   after the last line. Commands that need the format of ASSM/TED
;   change the text to it in place, and back when they are ready
;   (TOLINES and TOTEXT). So on tape and disk the format is that
;   of ASSM/TED, and the assembler itself did not change
; - lines are counted 1, 2, 3 ... as in ^L of the editor
; - no more room for patches, no delay after CR and LF
;
; Build: ptasm -65 -x3 -g1 -s -l "MAEEDIT.ASM" "MAEEDIT.pap"  "MAEEDIT.lst" "MAEEDIT.sym"
;
; Reconstructed source of ASSM/TED: Hans Otten, 2024 - 2026
;
;*****************************************************************
;
; Sources for the comments:
;  - ASSM/TED manual, Eastern House Software, with KIM errata
;  - listing by U.O. Schroder, 1980, how to adapt the I/O of the KIM version
;  - "Dissecting C.W. Moser's ASSM/TED 1.0", F. Turco, COMPUTE! April 1981
;  - the source of the Elektor Junior version
;  - tests of the original binary in a 6502 emulator
;
; Text file for the assembler and on tape, one entry for each line
;   2 bytes  line number, BCD, low byte first
;   n bytes  text, bit 7 is set in the last character. An empty line is 1 space
;   The file ends with an entry that has 0 in its third byte (TPRES points to it)
;
; Label file, one entry for each label
;   2 bytes  value, low byte first
;   n bytes  name, bit 7 is set in the last character
;   The name starts with  /  external label (.DE)
;                         !  macro name, followed by 2 bytes file sequence number
;                         .  label in a macro, followed by 2 bytes macro sequence number
;   The value of a macro name is the address of its .MD line in the text file
;   The file ends like the text file (SPRES points to the end)
;
; Tape file: a header record with HFILENO, HSTART, HEND, then a record with the data
;
; Relocatable object file (>OUTPUT), directives between the object code
;   $0F  previous 2 bytes are an external address, do not relocate
;   $1F  previous byte is the low byte of an internal address  (#L,)
;   $2F  previous byte is the high byte, low byte follows      (#H,)
;   $3F  a data byte follows (.BY)
;   $4F  an address follows (.SI .SE)
;   $5F  relocator on (.RS)     $6F  relocator off (.RC)
;   $7F  .DS, 2 bytes with the size follow
;
; Conventions of the ASSM/TED part
;   X is 0 almost everywhere, many routines depend on it: STX clears a variable,
;   (zp,X) is used as (zp), and INX chains select an error number or a pointer
;   Y is the index in the line buffer CRT.  Y = $50 means end of line
;
; Error numbers $20-$2F and $ED are printed with LDX #number, JSR ERR.0
;   $20 macro expansion before definition   $21 macro in expand state at .EN
;   $22 conditional suppress set at .EN     $23 macro definition not complete at .EN
;   $24 too many nested macros              $25 number of macro parameters is wrong
;   $27 macro definition overlaps file      $29 illegal nested definition
;   $2A non symbolic label in SET           $2B .ME without .MD
;   $2E overflow in number of macros        $2F overflow in number of files
;   $ED error in command input
;
; Keys of the editor (change them in KEYTAB)
;   arrows  ^E ^X ^S ^D       up, down, left, right
;   Home End      ^A ^Z       begin, end of line
;   PgUp PgDn     ^U ^P       page up, down
;   Ctrl-Home Ctrl-End ^T ^Y  begin, end of the text
;   Backspace     ^H          delete before the cursor
;   Del                       delete under the cursor
;   Ins           ^J          insert or overwrite
;   Tab                       spaces up to the next multiple of 8
;   ^B                        mark: start or stop selecting with the cursor keys.
;                             Shift with a cursor key also selects
;   ^C ^K ^V                  copy, cut, paste
;   ^F ^G ^R                  find, find next, replace
;   ^N                        new text
;   ^W                        save: store the text in the text area, no question
;   ^O                        load (open) a text from another place in memory
;   ^L                        go to a line. Only Return: draw the screen
;   ^Q                        quit
;
;*****************************************************************
;
; Settings
;
MAEORG      .EQU    $2000           ; start of the program
RELBUF      .EQU    $5100           ; relocatable buffer, 256 bytes
LABBEG      .EQU    $5200           ; label file
LABLIM      .EQU    $67FC           ; its end, 3 more bytes are used
CLPBEG      .EQU    $6800           ; cut and paste area of the editor
CLPLIM      .EQU    $7000           ; last byte + 1
TXTBEG      .EQU    $7000           ; text area
TXTLIM      .EQU    $DFFC           ; its end, 3 more bytes are used
;
INSLIN      .EQU    0               ; how Return in the editor moves the rows below down
                                    ; 0: print them again, always works, slow
                                    ; 1: ESC [1L, all newer terminals
                                    ; 2: ESC M, a real VT100
EDZP        .EQU    $D4             ; page zero of the editor, 18 bytes, is restored
;
;*****************************************************************
;
; Zeropage
;
NULVECTOR   =       $00             ; ^Y jumps here
USRVECTOR   =       $03             ; >USER command jumps here
BASVECTOR   =       $06             ; ^B jumps here (BASIC)
;
DISCI       =       $AC             ; input device: 0 = tape, 1 = disk (set by >LOOKUP)
DISCO       =       $AD             ; output device: 0 = tape, 1 = disk (set by >ENTER)
DISCCVEC    =       $AE             ; vector: >DC disk command, string at CRT,Y
DISC1       =       $B0             ; vector: >ENTER, open/close output file
DISC2       =       $B2             ; vector: >LOOKUP, open/close input file
DISCOVEC    =       $B4             ; vector: save TSTART..TEND to disk
DISCIVEC    =       $B6             ; vector: load TSTART..TEND from disk
;
SAVEM       =       $B9             ; (2 bytes, $B9-$BA) SPRES before adding a label
MACSUPPRS   =       $BB             ; <>0: inside a macro definition, skip lines
MACEXPAND   =       $BC             ; macro nesting depth, 0 = not expanding
MACSRCH     =       $BD             ; <>0: EVLABEX must look for a macro name
CALLEXP     =       $BE             ; <>0: macro call seen, .MD line still to come
;
CONDSUP     =       $BF             ; <>0: condition false, skip lines until ***
SYMBOLIC    =       $C0             ; <>0: last operand term was a label
LSTEXPOB    =       $C1             ; <>0: list object code of macros (.ES)
MACSEQ      =       $C2             ; (2) macro sequence number, for ...LABEL
FILESEQ     =       $C4             ; (2) file sequence number, for !!!LABEL
;
PURECL      =       $C8             ; address of the 256 byte relocatable buffer, low
PURECH      =       $C9             ; same, high
;
MGFLAG      =       $CA             ; <>0: .MG seen, keep this file in memory
MGADDR      =       $CB             ; (2) where the next source file is loaded
;
SAVE        =       $CE             ; scratch
DC          =       $CF             ; scratch
PNTR        =       $D0             ; index in MNEMMODS of the mnemonic found
PROCADDRS   =       $D1             ; (2) value of the operand expression
TPRES       =       $D3             ; (2) present end of the text file
SPRES       =       $D5             ; (2) present end of the label file
PC          =       $D7             ; (2) program counter (.BA)
REL         =       $D9             ; (2) address where object code is stored (.MC)
ERRORS      =       $DB             ; (2) error count, BCD
SCRAT0      =       $DD             ; (2) pointer to the current text line or label
SCRAT1      =       $DF             ; pointer low; hex letter seen (GETCRTHX)
SCRAT2      =       $E0             ; pointer high of SCRAT1; number of digits
SCRAT3      =       $E1             ; pointer low; scratch
SCRAT4      =       $E2             ; pointer high of SCRAT3; scratch
SUPPRESS0   =       $E3             ; <>0: suppress output (^O)
SAVEY       =       $E4             ; saves Y during character I/O
SAVEX       =       $E5             ; saves X during character I/O
;
LN2BOUT     =       $E6             ; <>0: source line still has to be listed
LNINDEX     =       $E7             ; column in the listing, 0 = nothing printed yet
LINELEN     =       $E9             ; index of last character of the source line
AUTOTAB     =       $EA             ; column of the mnemonic when formatting
;
TXST        =       $100            ; (2) text file start     ( >SET ts )
TXEN        =       $102            ; (2) text file end       ( te )
STST        =       $104            ; (2) label file start    ( ls )
STEN        =       $106            ; (2) label file end      ( le )
FIRST       =       $108            ; (2) line number, BCD; first parameter
LAST        =       $10A            ; (2) line number, BCD; second parameter
MANU        =       $10E            ; <>0: manuscript mode, no line numbers
FORMAT      =       $10F            ; <>0: tabulate output
FILENO      =       $110            ; file number wanted, 0 = any
HEXDEC      =       $111            ; <>0: decimal only; pass 3: next byte is a directive
TERM        =       $112            ; <>0: stop at an error (.CE clears it)
PASS        =       $113            ; 0 = pass 1, 1 = pass 2, $FF = pass 3 (>OUTPUT)
CONTAPE     =       $114            ; <>0: source continues on tape (.CT)
OSTORE      =       $116            ; <>0: store object code in memory (.OS)
TLIST       =       $117            ; <>0: make a listing (.LS)
ADDRS       =       $118            ; (2) value of one term of an expression
ADDPAD      =       $11A            ; line length; number of undefined labels; scratch
CURSAVE     =       $11C            ; (2) address of the line before the one found
EXT         =       $11E            ; <>0: expression has an internal label (relocate)
PRINTCTL    =       $11F            ; <>0: printer on ( >HARD SET )
CRTEX       =       $18F            ; actual macro parameters
LINECNTR    =       $120            ; line counter for the printer
PAGENUMB    =       $121            ; page number, BCD
RECPOINT    =       $122            ; index in the relocatable buffer
LOADNO      =       $123            ; 0 = read but do not store, 1 = load
TSTART      =       $124            ; (2) start address for load and save
TEND        =       $126            ; (2) end address + 1 for load and save
HFILENO     =       $128            ; file header on tape: file number, $EE = end mark
HSTART      =       $129            ; (2) file header: start address
HEND        =       $12B            ; (2) file header: end address + 1
DELAY1      =       $12D            ; delay counter
DELAY2      =       $12E            ; delay counter
ASLNSV      =       $12F            ; (2) line number where assembly starts
CRT         =       $135            ; line buffer, $135-$18A
;
TOP         =       $1FE            ; bottom of stack: address of the main source line
;
; Zeropage for Fast cassette interface
; Note: these overlap the disk vectors DISC2, DISCOVEC and DISCIVEC.
; Loading or saving a tape destroys those vectors
;
CHECKSUM    =       $B2             ; (16 bit checksum)
FORMBYTE    =       $B4
SYNCCOUNT   =       FORMBYTE
BITCOUNT    =       $B5
ADDR        =       $B6
COUNT       =       ADDR
;
; Page 1 for Fast cassete interface
;
; LOADNO    = $0123             ; 00 =No load, 01 = load
START       =       $0124           ; start address
END         =       $0126           ; End address + 1
;
; KIM I/O for character I/O, Break test and Fast Cassette interface
;
; Ports:
CPORT       =       $1702           ; Data port for I/O motor and ausio cassette
                                    ; bit 0 is motor control save recorder
                                    ; bit 1  is motor control load recorder
                                    ; bit 2 is read from cassette, bit 3 write to
CPORTD      =       $1703           ; Data direction register CPORT
SAD         =       $1740           ; TTY in bit, for breaktest
;
; KIM Monitor
GETCH       =       $1E5A           ; read from TTY in A with hardware echo
OUTCH       =       $1EA0           ; write to TTY
IRQVEC      =       $17FE           ; IRQ/BRK vector
KIMSAVE     =       $1C00           ; BRK entry of the KIM monitor
;
;  Editor: KIM-1
;
SBD     .EQU    $1742        ;bit 0 = 0 suppresses the echo
;
;  Page zero
;
GAPLO   .EQU    EDZP         ;cursor: first free byte of the gap
GAPHI   .EQU    EDZP+2       ;first character after the gap
PTR     .EQU    EDZP+4       ;address of a character
LPTR    .EQU    EDZP+6       ;its address as if the gap is not there
SELLO   .EQU    EDZP+8       ;selection, as LPTR
SELHI   .EQU    EDZP+10      ;selection end + 1
TMP     .EQU    EDZP+12
CNT     .EQU    EDZP+14
DST     .EQU    EDZP+16
ZPLEN   .EQU    18
;
TXROWS  .EQU    23           ;lines of text on the screen
WIDTH   .EQU    79           ;columns used
MAXCOL  .EQU    240          ;longest line that can be typed
INMAX   .EQU    30           ;longest answer to a question
;
;  Key codes of GETKEY, above ASCII
;
KUP     .EQU    $80
KDOWN   .EQU    $81
KRIGHT  .EQU    $82
KLEFT   .EQU    $83
KHOME   .EQU    $84
KEND    .EQU    $85
KPGUP   .EQU    $86
KPGDN   .EQU    $87
KDEL    .EQU    $88
KTOP    .EQU    $89
KBOT    .EQU    $8A
KINS    .EQU    $8B
;
;*****************************************************************
;
            .ORG    MAEORG
;
            JMP     COLDSTART
            JMP     WARMSTRT
;
; Addresses for changes in the binary
;
            .WORD   DEFAULTS        ; memory areas
            .WORD   HALAYOUT        ; 3 NOPs for JSR to your printer routine
            .WORD   EXIT0000        ; ^Y
            .WORD   ERR.0
            .WORD   HALAYOUT1
;
            JMP     LOADENTRY
            JMP     RECORDENT
;
; The Fast Cassette routines come first, because their timing must not change
;
; Fast Cassette: save START..END-1
; A bit is one pulse: 1 = about 430 us high, 0 = about 190 us, then low for about
; the same time (at 1 MHz)
; A byte is a 1 bit, 8 data bits (bit 7 first) and a 0 bit
; Record: 224 times sync $16 with 16 zero bits, $0F, data, 16 bit checksum
;
SAVEEXT     LDA     CPORTD          ; tape motor Data direction
            ORA     #$08            ; bit 3 cassette out
            STA     CPORTD
;
            LDA     #$E0            ; 224 sync bytes
            STA     COUNT
LOOPRECST   LDA     #$16
            JSR     WRITEBYTE
;
            LDA     #$10
            STA     SYNCCOUNT       ; 16 zero bits after each sync
LOOPDELSY   JSR     OUTZERO
            DEC     FORMBYTE
            BNE     LOOPDELSY
;
            DEC     COUNT
            BNE     LOOPRECST
;
            JSR     MOVESTAD        ; Start > Address
;
            LDA     #$0F            ; record start char.
            JSR     WRITEBYTE
;
            LDX     #$00
            STX     CHECKSUM
            STX     CHECKSUM+1
;
LOOPDATA    LDA     (ADDR,X)
            JSR     WRITEBYTE
            JSR     INCCOMP
            BCC     LOOPDATA
; write checksum
            LDA     CHECKSUM+1
            PHA
            LDA     CHECKSUM
            JSR     WRITEBYTE
            PLA
;
; Write byte A
;
WRITEBYTE   STA     FORMBYTE
            JSR     CHKSUMADD       ; update checksum
            JSR     OUTONE
            LDA     #$08            ; 8 bits
            STA     BITCOUNT
DATALOOP    ASL     FORMBYTE        ; shift left into carry
            BCC     ZEROBIT
            JSR     OUTONE
            BEQ     CKENDBY
ZEROBIT     JSR     OUTZERO
CKENDBY     DEC     BITCOUNT
            BNE     DATALOOP
;
; output a zero to tape
;
OUTZERO     LDA     #$20            ; 32 loops of 5 cycles
;
; write to tape
;
WRITE       PHA
            LDA     CPORT
            ORA     #$08            ; Out a '1' on bit 3
            STA     CPORT
            PLA
            PHA
            TAX
            JSR     LOOPD
            LDA     CPORT
            AND     #$F7            ; Out a '0 on bit 3
            STA     CPORT
            PLA
            TAX                     ; delay constant
LOOPD       DEX
            BNE     LOOPD
            RTS
;
OUTONE      LDA     #$50            ; 80 loops of 5 cycles
            BNE     WRITE
;
;   Delay for '0 time for read
;
READDELAY   LDX     #$30            ; 48 loops of 5 cycles
            BNE     LOOPD
;
; Move from Start Address to ADDR
;
MOVESTAD    LDA     START
            STA     ADDR
            LDA     START+1
            STA     ADDR+1
            RTS
;
INCCOMP     INC     ADDR
            BNE     SKIPINC
            INC     ADDR+1
SKIPINC     LDA     ADDR+1
            CMP     END+1
            BCC     NOTEND
            LDA     ADDR
            CMP     END
            BCC     NOTEND
            SEC
NOTEND      RTS
;
; Read from tape to (start) to (end)
;
; Fast Cassette: load a record.  Out: Z=1 if the checksum is ok
;
LOADEXT     LDX     #$00
            STX     COUNT
LOOPLOAD    JSR     READBYTE
            CMP     #$16            ; sync
            BNE     SKIP1
            INC     COUNT
            BNE     LOOPLOAD
;
SKIP1       LDY     COUNT
            CPY     #$0A            ; at least 10 syncs
            BCC     LOADEXT
            CMP     #$0F            ; record start?
            BNE     LOADEXT
            LDY     #$00
            STY     CHECKSUM
            STY     CHECKSUM+1
            JSR     MOVESTAD
;
; Now load data
;
LOOP69      JSR     READBYTE
            LDY     LOADNO
            BEQ     SKIPSTORE
            STA     (ADDR,X)
SKIPSTORE   JSR     INCCOMP
            BCC     LOOP69
            LDA     CHECKSUM+1
            PHA
            LDA     CHECKSUM
            PHA
            JSR     READBYTE
            PLA
            CMP     FORMBYTE        ; check checksum
            BNE     RETURN
            JSR     READBYTE
            PLA
            CMP     FORMBYTE
            RTS
RETURN      PLA
            LDA     #$FF            ; clear Z
            RTS
;
; Read a byte form tape
;
; Read a byte. The bit is read about 250 us after the start of the pulse:
; then a 1 is still high and a 0 is already low
;
READBYTE    JSR     INPORT
            BNE     READBYTE
WAITFOR1    JSR     INPORT
            BEQ     WAITFOR1        ; loop until 1
;
            JSR     READDELAY
            JSR     INPORT
            BEQ     WAITFOR1
;
WAITFOR0    JSR     INPORT
            BNE     WAITFOR0        ; wait till end of start bit
            LDA     #$08
            STA     BITCOUNT
;
WAITTOON    JSR     INPORT
            BEQ     WAITTOON        ; loop unitl 1
            JSR     READDELAY
            JSR     INPORT
            BEQ     PROCESS0        ; if '0' then zero else one
PROCESS1    JSR     INPORT
            BNE     PROCESS1        ; loop until '0'
            SEC
            BCS     ROTATEIN
PROCESS0    CLC
ROTATEIN    ROL     FORMBYTE        ; rotate carry
            DEC     BITCOUNT
            BNE     WAITTOON
            LDA     FORMBYTE
            JSR     CHKSUMADD
            LDA     FORMBYTE
            RTS
;
; Update checksum
;
; Add A to the 16 bit checksum
;
CHKSUMADD   CLC
            CLD
            ADC     CHECKSUM
            STA     CHECKSUM
            LDA     #$00
            ADC     CHECKSUM+1
            STA     CHECKSUM+1
            RTS
;
; Start here to load from the KIM monitor, with LOADNO, START and END filled in
; Stops with A = 00 good load, EE error
;
LOADENTRY   JSR     LOADEXT
            BNE     BAD
            LDA     #$00
B           BRK
            NOP
            NOP
            JMP     LOADENTRY
BAD         LDA     #$EE
            BNE     B
;
; Start here to save from the KIM monitor
;
RECORDENT   JSR     SAVEEXT
            BRK
            NOP
            NOP
            JMP     RECORDENT
;
; Read the tape input.  Z=1 if low
; Change AND #$FF to EOR #$FF if your recorder inverts the signal
;
INPORT      LDA     CPORT
            AND     #$FF
            AND     #$04
            RTS
;
; Cold start: set everything to its default, clear the text file
;
COLDSTART   LDX     #$FF
            TXS
            INX
            CLD
            JSR     SETUP
            LDY     #MESCOLD-MESERROR
            JSR     MESSAGE
;
; >CLEAR: empty the text file and print the memory areas
;
CLEAR       JSR     TXTCLEAR
            STX     HFILENO
            JSR     TD0OFF
            JSR     TD1OFF
            JMP     PRBOUNDS
;
; Warm start: keep text and labels. The first time after loading the program the
; defaults are set. The text is searched again, it can be loaded from outside
;
WARMSTRT    LDX     #$FF
            TXS
            INX
            CLD
            LDA     INITF
            CMP     #$A5
            BEQ     WARM1
            JSR     SETUP
            STX     HFILENO
WARM1       LDA     NUMF
            BNE     WARM2
            JSR     TXTSCAN
WARM2       JSR     TOTEXT
            JMP     PRBOUNDS
;
; Set the variables to their defaults.  In: X = 0
;
SETUP       STX     DISCI           ; input from tape
            STX     DISCO           ; output to tape
            STX     PASS
            STX     SUPPRESS0
            STX     PRINTCTL
            STX     MANU
            STX     LN2BOUT
            STX     LNINDEX
            STX     MACEXPAND
            STX     NUMF
            STX     ERRORS+1
            LDA     #$01
            STA     LINECNTR
            STA     PAGENUMB
            STA     FORMAT
            STA     ERRORS
            LDA     #$0B
            STA     AUTOTAB         ; mnemonic in column 11
            LDA     #$A5
            STA     INITF
            JSR     INIT
            JMP     SETBNDS
;
; Command loop. MONL0OFF also stops both tape motors
;
MONL0OFF    JSR     TD0OFF
            JSR     TD1OFF
MONLOOP
MONLOOP1    LDX     #$FF
            TXS
            INX
            CLD
            JSR     TOTEXT          ; plain text again
            JSR     CHKTXST
            STX     PASS
            JSR     OUTCR
;
; Read a command. SRCHCOM only returns when the command is unknown
;
LNCOM       LDX     #$FF
            STX     TERM            ; stop at errors
            STX     HEXDEC          ; parameters are decimal
            TXS
            INX
            STX     CONTAPE
            JSR     INLINE
            LDY     #$00
            JSR     NXTLETTER
            CPY     #$50
            BCS     LNCOM
            JSR     SRCHCOM
            LDX     #$ED            ; error in command input
            JMP     ERR.0
; Make the text file empty, as plain text and in the format of ASSM/TED
;
TXTCLEAR    LDA     TXST
            STA     TPRES
            LDA     TXST+1
            STA     TPRES+1
            JSR     TXTOLD
            TXA
            TAY
            STA     (TPRES),Y
;
; Write the end mark of the text file at TPRES+2.  In: X = 0
;
TXTEND0     TXA
            LDY     #$02
            STA     (TPRES),Y
            RTS
;
; >BREAK and ^C: back to the KIM monitor, G continues at the warm start
;
BREAK       LDX     #$00
            JSR     TOTEXT          ; not in the middle of a command
            BRK
            NOP
            JMP     WARMSTRT
;
; >GET Fx y
;
GET1        JSR     TOLINES
            JSR     GET
            JMP     MONLOOP
;
; >FORMAT SET n or CLEAR. n = number of characters for a label, max 31
;
FORMAT1     JSR     GETCRTUP
            STA     FORMAT
            CMP     #'C'
            BNE     FORMSETD
            STX     FORMAT
FORMSETD    JSR     NXTWORD
            CPY     #$50
            BCS     MONLOOP11
            STX     HEXDEC
            LDA     #$01
            STA     PASS
            JSR     OPERTST
            INC     PROCADDRS
            LDA     PROCADDRS
            AND     #$3F
            STA     AUTOTAB
MONLOOP11   JMP     MONLOOP1
;
; >MANUSCRIPT SET or CLEAR: print text without or with line numbers
;
MANUSCR     JSR     GETCRTUP
            STA     MANU
            CMP     #'C'
            BNE     MONLOOP12
            STX     MANU
MONLOOP12   JMP     MONLOOP1
;
; >ASSEMBLE LIST x or NOLIST x: clear the label file, assemble from line x
;
ASSMBLE     JSR     TOLINES
            STX     CONTAPE
            STX     PASS
            TYA
            PHA
            JSR     SPRESSTST
            JSR     STEND0
            STX     HEXDEC
            PLA
            TAY
            STX     TLIST
            JSR     GETCRTUP
            CMP     #'N'
            BEQ     ASLC
            CMP     #'L'
            BNE     ASGFRST
            INC     TLIST
ASLC        JSR     NXTWORD
ASGFRST     JSR     INFL
            LDA     FIRST
            STA     ASLNSV
            LDA     FIRST+1
            STA     ASLNSV+1
            JMP     ASSEMBLE
;
; >RUN label or address: call the program, it returns with RTS
;
RUN         LDA     #$01
            STX     HEXDEC
            STA     PASS
            JSR     OPERTST
            JSR     NXTWORD
            JSR     EXRUN
            LDX     #$00
            JSR     TXTSCAN         ; it may have changed TPRES
            JMP     MONLOOP1
;
EXRUN       JMP     (PROCADDRS)
;
; >PRINT x y: list lines.  PRINT / lists the last line, by searching for a line
; number that is too high: CURSAVE then points to the last line
;
PRINTP      JSR     TOLINES
            LDA     CRT,Y
            CMP     #'/'
            BNE     LIFL
            JSR     SR0TXST
            JSR     GETFRSTCH
            BEQ     LIFL            ; no text
            LDA     #$FF            ; line number $FFxx does not exist
            STA     FIRST+1
            JSR     FINDLNGE
            LDA     CURSAVE
            STA     SCRAT0
            LDA     CURSAVE+1
            STA     SCRAT0+1
            JSR     LILINE
            JMP     MONLOOP1
;
LIFL        JSR     INFL
            JSR     LILAST
            JMP     MONLOOP1
;
; Write the relocatable buffer as a file to tape 0 or disk
;
PUTRBUF     LDA     PURECL
            STA     HSTART
            CLC
            ADC     RECPOINT
            STA     HEND
            LDA     PURECH
            STA     HSTART+1
            ADC     #$00
            STA     HEND+1
            STX     RECPOINT
;
; Write header and data to tape 0 with motor control, or to disk
;
PUTIT       JSR     TD0ONW
            STY     SAVE
            JSR     PUTHF
            LDY     SAVE
            JSR     TD0OFW
            RTS
;
; Get file number Fnn from the command line in FILENO, 0 if there is none
;
GETFILNO    STX     FILENO
            JSR     GETCRTUP
            CMP     #'F'
            BNE     RETGFLN
            INY
            LDX     #LAST-TXST
            JSR     GETDECPARM
            LDA     LAST
            STA     FILENO
            JSR     NXTLETTER
RETGFLN     RTS
;
; List lines until line LAST or the end of the text.  In: flags of FINDLNGE
;
LILAST      BEQ     LILAST3
            BCC     LILINE
LILAST1     LDY     #$02
LILAST2     DEY
            BMI     LILINE
            LDA     LAST,Y
            CMP     (SCRAT0),Y
            BEQ     LILAST2
            BCS     LILINE
LILAST3     JSR     LIEND
            RTS
;
; List the line at SCRAT0, then go on with the next one
;
LILINE      JSR     CRTTXTLIN
            LDA     MANU
            BNE     LINOLNNR
            JSR     PRSPFRST
            JSR     OUT2SP
LINOLNNR    JSR     PRCRT
            JSR     OUTCR
            JSR     NXTLILA
            LDY     #$02
            LDA     (SCRAT0),Y
            BNE     LILAST1
;
; Print // and a new line
;
LIEND       JSR     CLRSPR
            JSR     OUTCR
            RTS
;
; Switch output on again and print //
;
CLRSPR      STX     SUPPRESS0
            LDA     #'/'
            JSR     OUTCHAR
            LDA     #'/'
            JSR     OUTCHAR
            RTS
;
; Get parameters x and y in FIRST and LAST and find line FIRST.
; Without y LAST is 0.  Without x and y FIRST is 0, LAST is $FFxx (all lines)
; Out: see FINDLNGE
;
INFL        LDX     #FIRST-TXST
            JSR     GETDECPARM
            CPY     #$50
            BCC     INLAST
            LDA     #$FF
            STA     LAST+1
            BNE     FINDLNGE
;
INLAST      JSR     NXTLETTER
            LDX     #LAST-TXST
            JSR     GETDECPARM
;
; Find line FIRST, or the first line with a higher number
; Out: SCRAT0 = address of the line, CURSAVE = address of the line before it
;      Z=1 C=0      end of text reached
;      Z=0 C=0 N=1  line found
;      Z=0 C=1      N=0  higher line found
;
FINDLNGE    JSR     SR0TXST
;
; As FINDLNGE, but search from SCRAT0
;
FNDEOF      LDY     #$02
            LDA     (SCRAT0),Y
            BNE     CMPLNNR
FNDLNGE     CLC
            RTS
;
CMPLNNR     DEY
            BMI     FNDLNGE
            LDA     (SCRAT0),Y
            CMP     FIRST,Y
            BEQ     CMPLNNR
            BCC     LNNRLESS
            LDA     #$01            ; N=0, C stays 1
            RTS
;
; Line number is too low: remember this line in CURSAVE, try the next one
;
LNNRLESS    LDA     SCRAT0
            STA     CURSAVE
            LDA     SCRAT0+1
            STA     CURSAVE+1
            JSR     NXTLILA
            JMP     FNDEOF
;
; Store A in the relocatable buffer.  Keeps Y
;
STINRBUF    STY     SAVE
            LDY     RECPOINT
            STA     (PURECL),Y
            INC     RECPOINT
            LDY     SAVE
            RTS
;
; Last part of .SI and .SE: store the operand as an address
;
SEILOW      LDA     PASS
            BPL     SEINP2
            LDA     #$4F            ; directive: address follows
            INC     HEXDEC
            JSR     STPROB
SEINP2      JMP     STPRLOPR
;
; A = first character of the entry at SCRAT0.  Z=1 at the end of the file
;
GETFRSTCH   LDY     #$02
            LDA     (SCRAT0),Y
            RTS
;
; Start pass 2, for >PASS
;
EXPASS2     INC     PASS
            JMP     ASAUTOP2
;
; Get a decimal parameter, error 9 if it contains a hex letter
; In: X = destination - TXST, Y = index in CRT
;
PARMDCML    JSR     PARM
            CPY     #$50
            BCS     RET4
            LDA     SCRAT1
            BEQ     RET4
ILLCHINDEC  LDX     #$00
            JMP     ERR.9
;
RET4        RTS
;
; As PARMDCML, the number must be followed by a space
;
GETDECPARM  JSR     PARMDCML
            LDA     #$20
            CMP     CRT,Y
            BNE     ILLCHINDEC
            RTS
;
; SCRAT0 = next line in the text file or next label in the label file
;
NXTLILA     JSR     INCSCR0
MVDLINE     JSR     INCSCR0
            LDA     (SCRAT0,X)
            BPL     MVDLINE
            JSR     INCSCR0
            RTS
;
; Copy the line at SCRAT0 to CRT, in columns if FORMAT is set
; Out: FIRST = line number, Y = index of the last character, X = 0
;
CRTTXTLIN   JSR     CLRCRTBUF
            LDA     (SCRAT0),Y
            STA     FIRST
            INY
            LDA     (SCRAT0),Y
            STA     FIRST+1
            INY
            LDA     FORMAT
            BEQ     UNTILEOL
            LDA     (SCRAT0),Y
            CMP     #$3B
            BEQ     UNTILEOL
            CMP     #$20
            BEQ     MNEMFIELD
            JSR     ONEWORD
MNEMFIELD   JSR     TONXTWRD
            LDX     AUTOTAB
            CMP     #$3B            ; ';'
            BEQ     UNTILEOL
            JSR     ONEWORD
            JSR     TONXTWRD
            CMP     #$3B            ; ';'
            BEQ     COMMFIELD
            JSR     ONEWORD
            JSR     TONXTWRD
            CMP     #$3B
            BNE     UNTILEOL
COMMFIELD   JSR     XNXTTAB
UNTILEOL    JSR     ONEWORD
            JMP     UNTILEOL
;
; Skip spaces in the text line.  Out: A = character, Y = index
;
TONXTWRD    LDA     (SCRAT0),Y
            INY
            CMP     #$20
            BEQ     TONXTWRD
            DEY
            RTS
;
; X = next tab position (multiple of 8)
;
XNXTTAB     INX
            TXA
            AND     #$07
            BNE     XNXTTAB
            RTS
;
; Copy one word and the space after it to CRT
; At the end of the line it does not return here, but to the caller of CRTTXTLIN
;
ONEWORD     CPX     #$50
            BCS     SAVEEOLY
            LDA     (SCRAT0),Y
            BMI     EOLABORT
            CMP     #$09            ; TAB?
            BEQ     NXTTAB
            STA     CRT,X
            INY
            INX
            CMP     #$20
            BNE     ONEWORD
            RTS
;
EOLABORT    AND     #$7F
            CMP     #$09
            BEQ     SAVEEOLY
            STA     CRT,X
SAVEEOLY    TXA
            TAY
            LDX     #$00
            PLA
            PLA
            RTS
;
NXTTAB      JSR     XNXTTAB
            INY
            BNE     ONEWORD
;
; Error entries. In: X = 0. Each INX adds 1, so X = error number at ERR.0
;
ERR.17      INX                     ; checksum error on tape load
ERR.16      INX                     ; illegal tape deck number
ERR.15      INX                     ; not used
            INX
            INX
ERR.12      INX                     ; line too long
ERR.11      INX                     ; not used
ERR.10      INX                     ; more than 9999 lines
ERR.F       INX                     ; overflow in text file
ERR.E       INX                     ; overflow in label file, label not inserted
ERR.D       INX                     ; expected hex characters, found none
ERR.C       INX                     ; illegal character in label
ERR.B       INX                     ; unimplemented addressing mode
ERR.A       INX                     ; error in or no operand
ERR.9       INX                     ; illegal character in decimal string
ERR.8       INX                     ; undefined label
ERR.7       INX                     ; .EN pseudo op missing
ERR.6       INX                     ; duplicate label
ERR.5       INX                     ; label missing in .DE or .DI
ERR.4       INX                     ; operand undefined (.BA, .MC, .DS, IFx)
ERR.3       INX                     ; illegal pseudo op
ERR.2       INX                     ; illegal mnemonic
ERR.1       INX                     ; branch out of range
;
; Print error message  !xx AT LINE yyyy/zz   In: X = error number
; Returns if TERM = 0, otherwise back to the command loop. Pass 3 always stops
;
ERR.0       TXA
            PHA
            LDX     #$00
            JSR     INCERRORS
            LDA     PASS
            BPL     PRERRMSG
            STA     TERM            ; pass 3: always stop
PRERRMSG    LDA     SUPPRESS0
            STA     DC
            STX     SUPPRESS0
            LDA     #$07            ; bell
            JSR     OUTCHAR
            JSR     PRASLNER
            JSR     OUTCR
            LDA     #'!'
            JSR     OUTCHAR
            PLA
            JSR     OUTBYTE
            TYA
            PHA
            LDY     #MESERROR-MESERROR
            JSR     MESSAGE
            PLA
            TAY
            JSR     PRSPFRST
            LDA     #'/'
            JSR     OUTCHAR
            LDA     HFILENO
            JSR     OUTBYTE
            JSR     OUTCR
            LDA     TERM
            BNE     TERMINATE
            LDA     DC
            STA     SUPPRESS0
            RTS
;
TERMINATE   LDA     #$FF
            STA     ERRORS
            JMP     MONL0OFF
;
; SCRAT0 = start of the text file
;
SR0TXST     LDA     TXST
            STA     SCRAT0
            LDA     TXST+1
            STA     SCRAT0+1
            RTS
;
; SCRAT0 = start of the label file
;
SR0STST     LDA     STST
            STA     SCRAT0
            LDA     STST+1
            STA     SCRAT0+1
            RTS
;
; Increment a 16 bit pointer. In: X = 0, Out: X = 0. A is changed
; The INX chain selects the pointer: X*2 is the offset from TPRES
;
INCSCR0     INX
            INX
INCREL      INX
INCPC       INX
INCSPRES    INX
            TXA
            ASL     A
            TAX
            INC     TPRES,X
            BNE     INCOK
            INC     TPRES+1,X
INCOK       LDX     #$00
            RTS
;
; As NXTWORD, but skip !!! or ... first. The 2 bytes after ! or . are a sequence
; number, and one of them could be a space
;
NXTWSK      LDA     CRT,Y
            CMP     #'!'
            BEQ     SKIP3
            BNE     COMP
;
; As NXTWORD, but skip ... first
;
COMP        LDA     CRT,Y
            CMP     #'.'
            BNE     NXTWORD
SKIP3       INY
            INY
            INY
;
; Skip the rest of this word and the spaces after it
;
NXTWORD     JSR     NXTSPACE
;
; Skip spaces
; In : Y = index in CRT
; Out: Y = index, A = character.  C=1 and Y=$50 at the end of the line
;
NXTLETTER   LDA     CRT,Y
            INY
            CPY     #$50
            BCS     RET1
            CMP     #' '
            BEQ     NXTLETTER
            DEY
RET1        RTS
;
; Find the next space.  Out: as NXTLETTER
;
NXTSPACE    LDA     CRT,Y
            INY
            CPY     #$50
            BCS     RET2
            CMP     #$20
            BNE     NXTSPACE
            DEY
RET2        RTS
;
; Print a text that ends with 0.  In: Y = text - MESERROR
;
MESSAGE     LDA     MESERROR,Y
            BNE     MESSDO
            RTS
;
MESSDO      JSR     OUTCHAR
            INY
            BNE     MESSAGE
;
MESERROR    .TEXT   " AT LINE"
            .BYTE   $00
MESLABS     .BYTE   $0D,$0A,$0A,$0A
            .TEXT   "LABEL FILE:  "
            .TEXT   "[ / = EXTERNAL ]"
            .BYTE   $0D,$0A,$0A,$00
MESPASS2    .TEXT   "READY FOR PASS 2"
            .BYTE   $0D,$0A,$00
MESPAGE     .TEXT   "PAGE "
            .BYTE   $00
MESCOLD     .BYTE   $0D,$0A
            .TEXT   "C 1979 BY C. MOSER"
            .BYTE   $0D,$0A,$0D,$0A,$00
;
; Print the line buffer.  In: Y = index of the last character.  Out: X = 0
;
PRCRT       LDX     #$00
PRCRTNXT    TXA
            PHA
            LDA     CRT,X
            JSR     OUTCHAR
            PLA
            TAX
            INX
            DEY
            BPL     PRCRTNXT
            LDX     #$00
            RTS
; Print > and read a line in CRT, at most 80 characters
; Editing keys: backspace, rubout, ^X = new line
;
INLINE      STX     SUPPRESS0
            LDA     #'>'
            JSR     OUTCHAR
            JSR     CLRCRTBUF
INCHALNE    JSR     INSAVXY
TSTBS       CMP     #$0D            ; CR
            BEQ     INLRET
            CMP     #$08            ; backspace?
            BEQ     CRTBACK
            CMP     #$7F
            BNE     TSTLINDEL
            LDA     #$5C
            JSR     OUTCHAR
CRTBACK     DEY
            BMI     LINEAGN
            LDA     #' '
            STA     CRT,Y
            BNE     INCHALNE
;
LINEAGN     JSR     OUTCR
            JMP     INLINE
;
TSTLINDEL   CMP     #$18            ; CTRL-X? Cancel?
            BEQ     LINEAGN
            STA     CRT,Y
            INY
            CPY     #$50
            BCC     INCHALNE
            LDA     #$07            ; bell
            JSR     OUTCHAR
            LDA     #$08            ; drop the last character
            JSR     OUTCHAR
            BNE     TSTBS
INLRET      RTS
;
; Fill CRT with spaces.  Out: Y = 0
;
CLRCRTBUF   LDY     #$55
            LDA     #' '
CLRCRTDO    STA     CRT,Y
            DEY
            BPL     CLRCRTDO
            INY
            RTS
;
PRSPFRST    JSR     OUTSP
;
; Print line number FIRST.  PRSPFRST prints a space first
;
PRFIRST     LDA     FIRST+1
            JSR     OUTBYTE
            LDA     FIRST
            JSR     OUTBYTE
            RTS
;
; Get a number from CRT, only the last 4 digits count
; In : X = destination - TXST, Y = index in CRT
;      HEXDEC = 0: hex digits allowed, else stop after a hex letter
; Out: SCRAT1 <> 0 if there was a hex letter, SCRAT2 = number of digits, X = 0
;
PARM        LDA     #$00
            STA     TXST,X
            STA     TXST+1,X
            STA     SCRAT1
            STA     SCRAT2
PARMGET     JSR     GETCRTHX
            BNE     PARMNITST
            LDX     #$00
            RTS
;
PARMNITST   PHA
            LDA     SCRAT1
            BEQ     PARMNIBOK
            LDA     HEXDEC
            BEQ     PARMNIBOK
            LDX     #$00
            PLA
            RTS
;
PARMNIBOK   INY
            TYA
            PHA
            LDY     #$04
PARMNIBIN   ASL     TXST,X
            ROL     TXST+1,X
            DEY
            BNE     PARMNIBIN
            PLA
            TAY
            PLA
            ORA     TXST,X
            STA     TXST,X
            JMP     PARMGET
;
; Get a hex digit from CRT,Y.  Out: A = 0-F, Z=0.  Z=1 if it is no hex digit
;
GETCRTHX    JSR     GETCRTUP
            CMP     #'0'
            BCC     NOTHEX
            CMP     #':'
            BCC     NUMHEX
            CMP     #'A'
            BCC     NOTHEX
            CMP     #'G'
            BCS     NOTHEX
            AND     #$0F
            CLC
            ADC     #$09
            INC     SCRAT1
NUMHEX      AND     #$0F
            INC     SCRAT2
            RTS
;
NOTHEX      LDA     #$00
            RTS
;
; A = character at CRT,Y in upper case
;
GETCRTUP    LDA     CRT,Y
;
; Change A to upper case
;
UPPERCASE   CMP     #'a'
            BCC     NOTLOWER
            CMP     #'{'
            BCS     NOTLOWER
            AND     #$DF            ; mask to upper case
NOTLOWER    RTS
;
; Search a word from CRT,Y in one of three tables. In: X = offset in the table
; SRCHCOM   commands and pseudo ops in COMTABLE, 2 characters + address
;           If found: does not return, jumps to the routine with X = 0 and
;           Y = next word
; SRCHMNEM  mnemonics in MNEMTABLE, 3 characters + opcode
; SRCHMODS  mnemonics in MNEMMODS
;           If found: Z=0, X and PNTR = index after the name
; Not found: Z=1, A = 0
;
SRCHCOM     LDA     #$00
            BEQ     STRTSRCH
SRCHMNEM    LDA     #$01
            BNE     STRTSRCH
SRCHMODS    LDA     #$FF
STRTSRCH    STA     SCRAT3
            STY     SCRAT4
CONTSRCH    LDY     SCRAT4
CMPNXT      LDA     SCRAT3
            BEQ     CMPCOM
            BPL     CMPMODS
            LDA     MNEMMODS,X
            BNE     COMPARE
            RTS
;
CMPMODS     LDA     MNEMTABLE,X
            BNE     COMPARE
            RTS
CMPCOM      LDA     COMTABLE,X
            BNE     COMPARE
            RTS
;
COMPARE     STA     ADDPAD
            JSR     GETCRTUP
            CMP     ADDPAD
            PHP
            TYA
            SEC
            SBC     SCRAT4
            INY
            INX
            PLP
            BEQ     MATCH23
            CMP     #$01
            BEQ     FALSE2ND
            CMP     #$02
            BEQ     FALSE3TH
            INX
FALSE2ND    INX
FALSE3TH    INX
            LDA     SCRAT3
            BMI     SKIPOPS
            BNE     CONTSRCH
            JMP     CONTSRCH
;
; Not this one: skip the opcodes, the count is in the low nibble of the first byte
;
SKIPOPS     LDA     MNEMMODS-1,X
            AND     #$0F
            STX     SCRAT2
            SEC
            ADC     SCRAT2
            TAX
            JMP     CONTSRCH
;
MATCH23     PHA
            LDA     SCRAT3
            BNE     MATCH3
            PLA
            CMP     #$01
            BNE     CMPNXT
            BEQ     MATCHOK
MATCH3      PLA
            CMP     #$02
            BNE     CMPNXT
MATCHOK     LDA     SCRAT3
            BEQ     XPSEUCOM
            STX     PNTR
            RTS
;
; Command or pseudo op found: remove the return address and jump to the routine
;
XPSEUCOM    LDA     COMTABLE,X
            STA     SCRAT3
            LDA     COMTABLE+1,X
            STA     SCRAT4
            PLA
            PLA
            CPX     #PSEUTABLE-COMTABLE ; pseudo op: operand starts here
            BCS     EXPSEU
            JSR     NXTWORD
            JMP     EXCOM
;
EXPSEU      JSR     NXTLETTER
EXCOM       LDX     #$00
            JMP     (SCRAT3)
;
; Command table
;
COMTABLE
            .TEXT   "BR"
            .WORD   BREAK           ; >BREAK        to the monitor
            .TEXT   "CL"
            .WORD   CLEAR           ; >CLEAR        clear text file, tape decks off
            .TEXT   "PU"
            .WORD   PUT             ; >PUT Fw x y   save lines; PUT X = end mark
            .TEXT   "FO"
            .WORD   FORMAT1         ; >FORMAT SET n / CLEAR
            .TEXT   "PR"
            .WORD   PRINTP          ; >PRINT x y    or PRINT / = last line
            .TEXT   "AS"
            .WORD   ASSMBLE         ; >ASSEMBLE LIST x
            .TEXT   "PA"
            .WORD   PASS1           ; >PASS         second pass
            .TEXT   "RU"
            .WORD   RUN             ; >RUN label
            .TEXT   "MA"
            .WORD   MANUSCR         ; >MANUSCRIPT SET / CLEAR
            .TEXT   "OU"
            .WORD   OUTPUT          ; >OUTPUT Fw    relocatable object file
            .TEXT   "ON"
            .WORD   ON              ; >ON n         tape motor on
            .TEXT   "OF"
            .WORD   OFF             ; >OFF n        tape motor off
            .TEXT   "HA"
            .WORD   HARD            ; >HARD SET / CLEAR / PAGE n
            .TEXT   "GE"
            .WORD   GET1            ; >GET Fx y     or GET APPEND
            .TEXT   "LA"
            .WORD   LABELS          ; >LABELS       print label file
            .TEXT   "ED"
            .WORD   EDITOR          ; >EDIT n       full screen editor
            .TEXT   "SE"
            .WORD   SET             ; >SET ts te ls le bs
            .TEXT   "US"
            .WORD   USRVECTOR       ; >USER         jump to $0003
            .TEXT   "DU"
            .WORD   DUPLCT          ; >DUPLICATE Fw copy tape 1 to 0
            .TEXT   "EN"
            .WORD   ENTER           ; >ENTER name   disk output file
            .TEXT   "LO"
            .WORD   LOOKUP          ; >LOOKUP name  disk input file
            .TEXT   "DC"
            .WORD   DISCCOM         ; >DC string    disk command
            .BYTE   $00
;
; Pseudo ops
;
PSEUTABLE
            .TEXT   "SI"
            .WORD   SI              ; .SI  store internal address
            .TEXT   "BA"
            .WORD   BA              ; .BA  begin assembly at
            .TEXT   "EN"
            .WORD   EN              ; .EN  end of source
            .TEXT   "BY"
            .WORD   BY              ; .BY  store bytes
            .TEXT   "SE"
            .WORD   SE              ; .SE  store external address
            .TEXT   "DI"
            .WORD   DI              ; .DI  define internal label
            .TEXT   "LS"
            .WORD   LS              ; .LS  listing on
            .TEXT   "LC"
            .WORD   LC              ; .LC  listing off
            .TEXT   "MC"
            .WORD   MC              ; .MC  store object code at
            .TEXT   "OC"
            .WORD   OC              ; .OC  do not store object code
            .TEXT   "OS"
            .WORD   OS              ; .OS  store object code
            .TEXT   "CE"
            .WORD   CE              ; .CE  continue after errors
            .TEXT   "CT"
            .WORD   CT              ; .CT  source continues on tape
            .TEXT   "RS"
            .WORD   RS              ; .RS  relocator on
            .TEXT   "DE"
            .WORD   DE              ; .DE  define external label
            .TEXT   "RC"
            .WORD   RC              ; .RC  relocator off
            .TEXT   "DS"
            .WORD   DS              ; .DS  define storage
            .TEXT   "ES"
            .WORD   ES              ; .ES  list macro object code
            .TEXT   "EC"
            .WORD   EC              ; .EC  do not list macro object code
            .TEXT   "EJ"
            .WORD   EJ              ; .EJ  eject page
            .TEXT   "MD"
            .WORD   MD              ; .MD  macro definition
            .TEXT   "ME"
            .WORD   ME              ; .ME  macro end
            .TEXT   "MG"
            .WORD   MG              ; .MG  macro global file
            .BYTE   $00
;
; Two addressing modes, for SRCHCOM
;
MODACCU     .TEXT   "A "
            .WORD   ACCU            ; accumulator
            .BYTE   $00
;
MODIND      .TEXT   ") "
            .WORD   INDABS          ; (abs), only JMP
            .BYTE   $00
;
; Instructions with one opcode
;
MNEMTABLE
            .TEXT   "TAX"
            .BYTE   $AA
            .TEXT   "TAY"
            .BYTE   $A8
            .TEXT   "TSX"
            .BYTE   $BA
            .TEXT   "TXA"
            .BYTE   $8A
            .TEXT   "TXS"
            .BYTE   $9A
            .TEXT   "TYA"
            .BYTE   $98
            .TEXT   "CLC"
            .BYTE   $18
            .TEXT   "CLD"
            .BYTE   $D8
            .TEXT   "CLI"
            .BYTE   $58
            .TEXT   "CLV"
            .BYTE   $B8
            .TEXT   "SEC"
            .BYTE   $38
            .TEXT   "SED"
            .BYTE   $F8
            .TEXT   "SEI"
            .BYTE   $78
            .TEXT   "NOP"
            .BYTE   $EA
            .TEXT   "RTI"
            .BYTE   $40
            .TEXT   "RTS"
            .BYTE   $60
            .TEXT   "DEX"
            .BYTE   $CA
            .TEXT   "DEY"
            .BYTE   $88
            .TEXT   "INX"
            .BYTE   $E8
            .TEXT   "INY"
            .BYTE   $C8
            .TEXT   "PHA"
            .BYTE   $48
            .TEXT   "PHP"
            .BYTE   $08
            .TEXT   "PLA"
            .BYTE   $68
            .TEXT   "PLP"
            .BYTE   $28
            .TEXT   "BRK"
            .BYTE   $00
;
            .BYTE   $00
;
; Branch instructions
;
MNEMBRA
            .TEXT   "BCC"
            .BYTE   $90
            .TEXT   "BCS"
            .BYTE   $B0
            .TEXT   "BEQ"
            .BYTE   $F0
            .TEXT   "BMI"
            .BYTE   $30
            .TEXT   "BNE"
            .BYTE   $D0
            .TEXT   "BPL"
            .BYTE   $10
            .TEXT   "BVC"
            .BYTE   $50
            .TEXT   "BVS"
            .BYTE   $70
;
            .BYTE   $00
;
; Instructions with more addressing modes
;   3 bytes  name
;   1 byte   bits 7-4: modes 1-4,  bits 3-0: number of opcodes that follow
;   1 byte   bits 7-0: modes 5-12
;   n bytes  opcodes, for each bit that is 1
; Modes: 1 abs    2 abs,X   3 abs,Y   4 (abs)
;        5 zp     6 zp,X    7 zp,Y    8 (zp),Y   9 (zp,X)  11 immediate  12 accu
;
MNEMMODS    .TEXT   "ROR"
            .BYTE   %11000000+5
            .BYTE   %11000001
            .BYTE   $6E,$7E,$66,$76,$6A
;
            .TEXT   "ADC"
            .BYTE   %11100000+8
            .BYTE   %11011010
            .BYTE   $6D,$7D,$79,$65,$75,$71,$61,$69
;
            .TEXT   "AND"
            .BYTE   %11100000+8
            .BYTE   %11011010
            .BYTE   $2D,$3D,$39,$25,$35,$31,$21,$29
;
            .TEXT   "ASL"
            .BYTE   %11000000+5
            .BYTE   %11000001
            .BYTE   $0E,$1E,$06,$16,$0A
;
            .TEXT   "BIT"
            .BYTE   %10000000+2
            .BYTE   %10000000
            .BYTE   $2C,$24
;
            .TEXT   "CMP"
            .BYTE   %11100000+8
            .BYTE   %11011010
            .BYTE   $CD,$DD,$D9,$C5,$D5,$D1,$C1,$C9
;
            .TEXT   "CPX"
            .BYTE   %10000000+3
            .BYTE   %10000010
            .BYTE   $EC,$E4,$E0
;
            .TEXT   "CPY"
            .BYTE   %10000000+3
            .BYTE   %10000010
            .BYTE   $CC,$C4,$C0
;
            .TEXT   "DEC"
            .BYTE   %11000000+4
            .BYTE   %11000000
            .BYTE   $CE,$DE,$C6,$D6
;
            .TEXT   "EOR"
            .BYTE   %11100000+8
            .BYTE   %11011010
            .BYTE   $4D,$5D,$59,$45,$55,$51,$41,$49
;
            .TEXT   "INC"
            .BYTE   %11000000+4
            .BYTE   %11000000
            .BYTE   $EE,$FE,$E6,$F6
;
            .TEXT   "JMP"
            .BYTE   %10010000+2
            .BYTE   %00000000
            .BYTE   $4C,$6C
;
            .TEXT   "LDA"
            .BYTE   %11100000+8
            .BYTE   %11011010
            .BYTE   $AD,$BD,$B9,$A5,$B5,$B1,$A1,$A9
;
;           .BYTE  $AE , $BE , $A6 , $B6 , $A2                      ;65C02?
;
            .TEXT   "LDX"
            .BYTE   %10100000+5
            .BYTE   %10100010
            .BYTE   $AE,$BE,$A6,$B6,$A2
;
            .TEXT   "LDY"
            .BYTE   %11000000+5
            .BYTE   %11000010
            .BYTE   $AC,$BC,$A4,$B4,$A0
;
; LSR has 5 modes but only 4 opcodes. For LSR A the next byte is used: the J of
; JSR is $4A, the opcode of LSR A.  Keep LSR in front of JSR!
;
            .TEXT   "LSR"
            .BYTE   %11000000+4
            .BYTE   %11000001
            .BYTE   $4E,$5E,$46,$56
;
            .TEXT   "JSR"
            .BYTE   %10000000+1
            .BYTE   %00000000
            .BYTE   $20
;
            .TEXT   "ORA"
            .BYTE   %11100000+8
            .BYTE   %11011010
            .BYTE   $0D,$1D,$19,$05,$15,$11,$01,$09
;
            .TEXT   "ROL"
            .BYTE   %11000000+5
            .BYTE   %11000001
            .BYTE   $2E,$3E,$26,$36,$2A
;
            .TEXT   "SBC"
            .BYTE   %11100000+8
            .BYTE   %11011010
            .BYTE   $ED,$FD,$F9,$E5,$F5,$F1,$E1,$E9
;
            .TEXT   "STA"
            .BYTE   %11100000+7
            .BYTE   %11011000
            .BYTE   $8D,$9D,$99,$85,$95,$91,$81
;
            .TEXT   "STX"
            .BYTE   %10000000+3
            .BYTE   %10100000
            .BYTE   $8E,$86,$96
;
            .TEXT   "STY"
            .BYTE   %10000000+3
            .BYTE   %11000000
            .BYTE   $8C,$84,$94
;
            .BYTE   $00
;
; .MG: macro global, the next files are loaded after this one
;
MG          INC     MGFLAG
            JMP     ASGOON
;
; .DS n: skip n bytes. Pass 3 writes $7F and the size
;
DS          LDA     TLIST
            BEQ     BLOCKSIZE
            LDA     PASS
            CMP     #$01
            BNE     BLOCKSIZE
            LDA     MACEXPAND
            BNE     BLOCKSIZE
            JSR     PRPC
            LDA     #$05            ; listing: address printed, column 5
            STA     LNINDEX
BLOCKSIZE   JSR     OPERTST
            LDA     ADDPAD
            BEQ     EXDS
            STY     TERM
            JMP     ERR.4           ;OPERAND UNDEFINED
;
EXDS        LDA     PROCADDRS
            CLC
            ADC     PC
            STA     PC
            LDA     PROCADDRS+1
            ADC     PC+1
            STA     PC+1
            LDA     PROCADDRS
            CLC
            ADC     REL
            STA     REL
            LDA     PROCADDRS+1
            ADC     REL+1
            STA     REL+1
            LDA     PASS
            BPL     ASGOON1
            LDA     #$7F            ; directive: .DS
            INC     HEXDEC
            JSR     STPROB
            LDA     PROCADDRS
            INC     HEXDEC
            JSR     STPROB
            LDA     PROCADDRS+1
            INC     HEXDEC
            JSR     STPROB
ASGOON1     JMP     ASGOON
;
; .EJ: new page on the printer
;
EJ          LDA     PASS
            BEQ     ASGOON2
            BMI     ASGOON2
            LDA     TLIST
            BEQ     ASGOON2
            LDA     PRINTCTL
            BEQ     ASGOON2
            JSR     HAPAGE
ASGOON2     JMP     ASGOON
;
; .RS: relocator on
;
RS          LDA     #$5F            ; directive: relocator on
            JMP     P3RDIR
;
; .CE: continue after errors
;
CE          STX     TERM
            BEQ     ASGOON3
;
; .OS: store object code.  Y is not 0 here, so STY sets the switch
;
OS          STY     OSTORE
            BEQ     ASGOON3
;
; .OC: do not store object code
;
OC          STX     OSTORE
            BEQ     ASGOON3
;
; .CT: source continues on tape
;
CT          STY     CONTAPE
            BEQ     ASGOON3
;
; .LS: listing on
;
LS          STY     TLIST
            BEQ     ASGOON3
;
; .LC: listing off
;
LC          STX     TLIST
ASGOON3     JMP     ASGOON
;
; .SI address: store an internal address
;
SI          JSR     OPERTST
            INC     EXT
            JMP     SEILOW
;
; .SE address: store an external address
;
SE          JSR     OPERTST
            LDX     #$00
            STX     EXT
            JMP     SEILOW
;
; .BA address: set PC and REL. A label on this line gets the new address
; In pass 3 the buffer is written, because each record starts with its address
;
BA          LDA     SCRAT0
            PHA
            LDA     SCRAT0+1
            PHA
            JSR     OPERTST
            LDA     ADDPAD
            BEQ     EXBA
            STY     TERM
            JMP     ERR.4
;
EXBA        PLA
            STA     SCRAT0+1
            PLA
            STA     SCRAT0
            LDA     PROCADDRS
            STA     PC
            STA     REL
            LDA     PROCADDRS+1
            STA     PC+1
            STA     REL+1
            LDA     CRT
            CMP     #' '
            BEQ     BAP3
            LDA     PASS
            BNE     BAP3
            JSR     CHNGEVALUE
BAP3        LDA     PASS
            BPL     ASGOON4
            JSR     PUTRBUFR
ASGOON4     JMP     ASGOON
;
; .MC address: store the object code at another address, PC does not change
;
MC          LDA     TERM
            PHA
            STY     TERM
            JSR     OPERTST
            PLA
            STA     TERM
            LDA     PROCADDRS
            STA     REL
            LDA     PROCADDRS+1
            STA     REL+1
            JMP     ASGOON
;
BYOPER      JSR     OPERTST
            LDA     PROCADDRS
            JSR     BYSTORE
BYDONE      JSR     NXTLETTER
            CPY     #$50
            BCS     ASGOON4
            BCC     BYOPRS
;
; .BY: store bytes and 'strings'
;
BY          CPY     #$50
            BCC     BYOPRS
OPER        JSR     ERR.A
            JMP     ASGOON
;
BYOPRS      CMP     #$3B            ; ';'
            BEQ     ASGOON4
            CMP     #$27            ; '
            BNE     BYOPER
BYSTRING    INY
            CPY     #$50
            BCS     OPER
            LDA     CRT,Y
            CMP     #$27            ; '
            BNE     BYNXTCH
            INY
            BNE     BYDONE
;
BYNXTCH     JSR     BYSTORE
            CLV
            BVC     BYSTRING
;
; Store a data byte. Pass 3 writes $3F first
;
BYSTORE     PHA
            LDA     PASS
            BPL     BYSTDAT
            LDA     #$3F            ; directive: data byte
            INC     HEXDEC
            JSR     STPROB
BYSTDAT     PLA
            JSR     STPROB
            RTS
;
; label .DI value: internal label
;
DI          JSR     DEFLAB
            JSR     CHNGEVALUE
            JMP     ASGOON
;
; label .DE value: external label. In pass 1 a / is inserted before the name
;
DE          JSR     DEFLAB
            BNE     EXTMARKED
            LDY     #$01
MARKEXT     INY
            LDA     (SAVE),Y
            BPL     MARKEXT
INSERT      LDA     (SAVE),Y        ; shift the name 1 position
            INY
            STA     (SAVE),Y
            DEY
            DEY
            CPY     #$01
            BNE     INSERT
            INY
            LDA     #$2F            ; / = external
            STA     (SAVE),Y
            JSR     INCSPRES
            JSR     STEND0
EXTMARKED   JSR     CHNGEVALUE
            JMP     ASGOON
;
; For .DE and .DI: get operand and label.  Out: SAVE = address of the label
; entry (2 bytes, uses DC too), Z=1 in pass 1
;
DEFLAB      JSR     OPERTST
            LDA     CRT
            CMP     #$20
            BNE     LABWHERE
            JSR     ERR.5
            JMP     ASGOON
;
LABWHERE    LDY     #$00
            JSR     EVLABEX
            LDA     SCRAT0
            STA     SAVE
            LDA     SCRAT0+1
            STA     SAVE+1
            LDA     PASS
            BEQ     RETZIFP1
            STX     EXT
            LDA     #$FF
RETZIFP1    RTS
;
; Value of the label at SAVE = PROCADDRS
;
CHNGEVALUE  LDY     #$00
            LDA     PROCADDRS
            STA     (SAVE),Y
            INY
            LDA     PROCADDRS+1
            STA     (SAVE),Y
            RTS
;
; .EN: check for open macros and conditions, then start pass 2 or stop
;
EN          JSR     PRASLIN
            LDA     MACEXPAND
            BNE     MACEXPEN
            LDA     CONDSUP
            BNE     CONSUPEN
            LDA     MACSUPPRS
            BNE     MACDEFEN
            BEQ     EXEN
;
MACEXPEN    LDX     #$21
            BNE     ERR01           ;MACRO IN EXP STATE AT .EN
;
CONSUPEN    LDX     #$22
            BNE     ERR01
;
MACDEFEN    LDX     #$23
ERR01       JSR     ERR.0           ;MACRO DEF INCOMPLETE AT .EN
EXEN        LDA     PASS
            BEQ     STRTPASS2
            BMI     ENPASS3
            LDA     TLIST
            JMP     ENPASS2
;
ENPASS3     JSR     PUTRBUFR
            JMP     MONL0OFF
;
STRTPASS2   INC     PASS
            LDA     CONTAPE
            BEQ     ASAUTOP2
            JSR     TD0OFW
            LDY     #MESPASS2-MESERROR ; READY FOR PASS 2
            JSR     MESSAGE
            JMP     MONL0OFF
;
; >OUTPUT Fw: pass 3, write a relocatable object file to tape 0 or disk
;
OUTPUT      JSR     TOLINES
            STX     RECPOINT
            JSR     GETFILNO
            STX     HEXDEC
            LDX     #$FF
            STX     PASS
            STX     LAST
;
; Start of a pass: find the first line again
;
ASAUTOP2    LDA     ASLNSV
            STA     FIRST
            LDA     ASLNSV+1
            STA     FIRST+1
            JSR     FINDLNGE
;
; Start of a pass: reset stack and variables, PC = $0200
;
ASSEMBLE    LDX     #$00
            STX     LN2BOUT
            STX     ERRORS+1
            STX     ERRORS
            LDX     #$FF
            TXS
            INX
            STX     OSTORE
            STX     MGFLAG
            LDA     TXST
            STA     MGADDR
            LDA     TXST+1
            STA     MGADDR+1
            LDA     #$01
            STA     FILESEQ
            STX     FILESEQ+1
            STX     MACSEQ
            STX     MACSEQ+1
            STX     MACSUPPRS
            STX     MACEXPAND
            STX     CONDSUP
            STX     LSTEXPOB
            LDA     #$00
            STA     PC              ; default address $0200
            STA     REL
            LDA     #$02
            STA     PC+1
            STA     REL+1
            LDA     PASS
            BPL     ASNEW
            JSR     RESETRBUF
            JMP     ASNEW
;
; Every line and pseudo op ends here: go to the next line
; The address of the current line is on the stack (high, low). A macro call adds
; the address of the .MD line, .ME drops it and so returns to the calling line
;
ASGOON      LDX     #$00
            PLA
            STA     SCRAT0
            PLA
            STA     SCRAT0+1
            JSR     NXTLILA
;
; Assemble the line at SCRAT0. At the end of the text load the next file (.CT)
;
ASNEW       LDA     SCRAT0+1
            PHA
            LDA     SCRAT0
            PHA
            STX     EXT
            JSR     GETFRSTCH
            BNE     ASLINE
            LDA     MACSUPPRS
            BEQ     INCFILSEQ
            LDX     #$27
            JSR     ERR.0           ;MACRO DEF OVERLAPS FILE-BOUND
INCFILSEQ   INC     FILESEQ
            BNE     TSTCTAPE
            INC     FILESEQ+1
            BNE     TSTCTAPE
            LDX     #$2F
            JSR     ERR.0           ;OVRFLW IN FILE SEQ COUNT
TSTCTAPE    LDA     CONTAPE
            BNE     NXTFILE
            LDA     #$01
            STA     TERM
            JMP     ERR.7
;
; Load the next source file from tape 1 or disk, after the .MG file if any
;
NXTFILE     JSR     PRASLIN
            JSR     OUTCR
            JSR     OUTCR
            JSR     OUTCR
            LDA     MGFLAG
            BEQ     NOMG
            LDA     TPRES
            STA     MGADDR
            LDA     TPRES+1
            STA     MGADDR+1
NOMG        LDA     #$00
            STA     MGFLAG
            LDA     MGADDR
            STA     TPRES
            LDA     MGADDR+1
            STA     TPRES+1
            STX     FILENO
            JSR     GSA
            JSR     RNUM
            LDA     #$00
            STA     HEXDEC
            LDA     ASLNSV
            STA     FIRST
            LDA     ASLNSV+1
            STA     FIRST+1
            LDA     MGADDR
            STA     SCRAT0
            LDA     MGADDR+1
            STA     SCRAT0+1
            LDX     #$FF
            TXS
            INX
            JMP     ASNEW
;
; Assemble one line. In: SCRAT0 = address, also on the stack
;
ASLINE      LDX     #$00
            LDA     TLIST
            BEQ     TERMNTYET
            JSR     PRASLIN
            LDA     PASS
            CMP     #$01
            BNE     TERMNTYET
            LDA     MACEXPAND
            BEQ     TERMLLINE
            LDA     LSTEXPOB
            BEQ     TERMNTYET
TERMLLINE   JSR     OUTCR
TERMNTYET   JSR     CRTTXTLIN
            STY     LINELEN
            INC     LN2BOUT
            LDY     #$00
            LDA     CRT,Y
            CMP     #$3B            ; ';'
            BEQ     MACRINP
            JSR     NXTWORD
MACRINP     STX     MACSRCH
            LDA     MACSUPPRS
            BEQ     ASSUPR
            LDX     #ATMEMDEN-ATCOND ; only .ME, .MD and .EN
            JSR     SRCHAT
            JMP     ASGOON
;
ASSUPR      LDA     CONDSUP
            BEQ     CMNTONLY
            LDX     #ATSTARS-ATCOND ; only *** and .EN
            JSR     SRCHAT
            JMP     ASGOON
;
; Label field. Labels are only stored in pass 1
;
CMNTONLY    LDY     #$00
            LDA     CRT,Y
            CMP     #$3B
            BNE     NEWLAB
ASGOON5     JMP     ASGOON
;
NEWLAB      CMP     #$20
            BEQ     NONEWLAB
            LDA     PASS
            BNE     NONEWLAB
            JSR     NEWLABEL
NONEWLAB    JSR     NXTWSK
            LDA     CRT,Y
            CMP     #$3B            ; ';'
            BEQ     ASGOON5
            CPY     #$50
            BCS     ASGOON5
            CMP     #'.'
            BNE     MNEM
            INY
            LDA     CRT+2,Y         ; 2 characters, then a space?
            CMP     #$20
            BEQ     FIEXPSEU
PSEUER      JSR     ERR.3
            JMP     ASGOON
FIEXPSEU    LDX     #PSEUTABLE-COMTABLE ; pseudo ops only
            JSR     SRCHCOM
            LDX     #$00
            JMP     PSEUER
;
; Mnemonic field: conditional operators and macros have no space at position 4,
; or are not found in the tables
;
MNEM        LDA     CRT+3,Y
            CMP     #$20
            BNE     IFPSEU
            JSR     SRCHMNEM
            BEQ     BRA0
            LDA     MNEMTABLE,X
LASTOB      JSR     STPROB
            JMP     ASGOON
;
; Branch instructions: operand - PC - 2 must be from -128 to 127
; (PC is already 1 higher because of the opcode, CLC takes off 1 more)
;
BRA0        LDX     #MNEMBRA-MNEMTABLE ; branches only
            JSR     SRCHMNEM
            BEQ     MOD
            LDA     MNEMTABLE,X
            JSR     STPROB
            JSR     NXTWORD
            LDA     PASS
            BEQ     LASTOB1
            JSR     OPERTST
            CLC                     ; C=0: subtract 1 more
            LDA     PROCADDRS
            SBC     PC
            PHA
            LDA     PROCADDRS+1
            SBC     PC+1
            BNE     BRA11
            PLA
            CMP     #$80
            BCC     LASTOB1
RANGEER     JSR     ERR.1
            JMP     LASTOB
;
BRA11       CMP     #$FF
            BNE     BRA2
            PLA
            CMP     #$80
            BCC     RANGEER
LASTOB1     JMP     LASTOB
;
BRA2        PLA
            JMP     RANGEER
;
; Instructions with more addressing modes, immediate first
;
MOD         LDX     #$00
            JSR     SRCHMODS
            BNE     WHICHMODE
IFPSEU      JMP     IFPSEU1
;
WHICHMODE   JSR     NXTLETTER
            LDA     CRT,Y
            CMP     #$23            ; '#'
            BNE     ACCU1
            LDX     #$0B            ; mode 11: immediate
            JSR     FETCHOP
            LDX     #ATLABLH-ATCOND ; #L, or #H, ?
            JSR     SRCHAT
            INY
            LDA     CRT,Y
            CMP     #$27
            BNE     IMMLABEX
            LDA     CRT+1,Y
            JMP     LASTOB
;
IMMLABEX    LDX     #$00
            JSR     OPERTST
            LDA     PROCADDRS
            JMP     LASTOB
;
IMMLABL     JSR     OPERTST
            LDA     PROCADDRS
            JSR     STPROB
            LDA     EXT
            BEQ     ASGOON6
            LDA     #$1F            ; directive: low byte
            BNE     P3RDIR
;
IMMLABH     JSR     OPERTST
            LDA     PROCADDRS+1
            JSR     STPROB
            LDA     EXT
            BEQ     ASGOON6
            LDA     #$2F            ; directive: high byte
;
; Write relocation directive A in pass 3, nothing in the other passes
;
P3RDIR      PHA
            LDA     PASS
            BPL     NOTP3
            PLA
            INC     HEXDEC
            PHA
            JSR     STPROB
            PLA
            CMP     #$2F            ;
            BEQ     P3LALSO
ASGOON6     JMP     ASGOON
;
NOTP3       PLA
            JMP     ASGOON
P3LALSO     LDA     PROCADDRS
            INC     HEXDEC
            JMP     LASTOB
;
; Store the high byte of an address. In pass 3 an external address is followed by $0F
;
EXTP3       JSR     STPROB
            LDA     EXT
            BNE     ASGOON6
            LDA     #$0F            ; directive: external address
            JMP     P3RDIR
;
ACCU        LDX     #$0C            ; mode 12: accumulator
            JSR     FETCHOP
            JMP     ASGOON
;
; Find the addressing mode: accumulator, *zero page, (indirect), absolute
;
ACCU1       LDX     #MODACCU-COMTABLE ; A followed by a space?
            JSR     SRCHCOM
            TAX
            LDA     CRT,Y
            CMP     #$2A
            BNE     INDIR
            INY
            JSR     GETOPER
            BEQ     ZEROPG
            LDX     #ATZXY-ATCOND   ; ,X or ,Y
            BNE     ABSINDX
;
INDIR       CMP     #'('
            BNE     ABS1
            INY
            JSR     GETOPER
            LDX     #MODIND-COMTABLE ; ) followed by a space?
            JSR     SRCHCOM
            LDX     #ATINDXY-ATCOND ; ,X) or ),Y
            BNE     ABSINDX
;
ABS1        JSR     GETOPER
            BEQ     ABS
            LDX     #ATAXY-ATCOND   ; ,X or ,Y
ABSINDX     JSR     SRCHAT
            TAX
            JMP     OPER
;
; Absolute modes, X = mode number after the INX chain (see MNEMMODS)
;
INDABS      INX
ABSY        INX
ABSX        INX
ABS         INX
            JSR     FETCHOP
STPRLOPR    LDA     PROCADDRS       ; low byte first
            JSR     STPROB
            LDA     PROCADDRS+1
            JMP     EXTP3
;
; Zero page modes, X = mode number after the INX chain (see MNEMMODS)
; Error 0 if the high byte of the operand is not 0
;
INDX        INX
INDY        INX
ZEROY       INX
ZEROX       INX
ZEROPG      INX
            INX
            INX
            INX
            INX
            JSR     FETCHOP
            LDA     PROCADDRS
            JSR     STPROB
            LDA     PROCADDRS+1
            BEQ     ASGOOND
            LDX     #$00
            LDA     PASS
            BEQ     ASGOOND
            JSR     ERR.0           ; error 0: not a zero page address
ASGOOND     JMP     ASGOON
;
; Store the opcode for mode X of the instruction at PNTR
; Counts the 1 bits before the bit of this mode
;
FETCHOP     STX     SCRAT0
            LDX     PNTR
            LDA     MNEMMODS+1,X
            STA     SCRAT0+1
            LDA     #$04            ; 4 modes in the first byte
            STA     SCRAT1
            LDA     MNEMMODS,X
NXTA        DEC     SCRAT1
            BMI     TRYZOPS
            ASL     A
            BCC     DONTSKA
            INX
DONTSKA     DEC     SCRAT0
            BNE     NXTA
            BCS     FETCHIT
MODEER      LDX     #$00
            JSR     ERR.B           ;  ;UNIMPLEMENTED ADDR MODE
            RTS
;
TRYZOPS     LDA     SCRAT0+1
NXTZOP      ASL     A
            BCC     DONTSKZ
            INX
DONTSKZ     DEC     SCRAT0
            BNE     NXTZOP
            BCC     MODEER
FETCHIT     LDA     MNEMMODS+1,X
;
; Store an object byte.  In: A = byte.  Out: X = 0
; Pass 1: only count.  Pass 2: list it, store it if .OS.  Pass 3: to the buffer
;
STPROB      PHA
            LDX     #$00
            LDA     PASS
            BEQ     SKIPSTOR
            BMI     P3STORE
            LDA     TLIST
            BEQ     STOBJBYT
            LDA     MACEXPAND
            BEQ     PROB
            LDA     LSTEXPOB
            BEQ     STOBJBYT
PROB        LDA     LNINDEX
            BNE     PROBNL
PR1EOB      LDA     #$05
            STA     LNINDEX
            JSR     PRPC
PROBNL      LDA     LNINDEX
            CMP     #$0E            ; line full: 3 bytes printed
            BNE     PROBJBYT
            JSR     PRASLIN
            JSR     OUTCR
            JMP     PR1EOB
;
PROBJBYT    JSR     OUTSP
            LDA     LNINDEX
            CLC
            ADC     #$03
            STA     LNINDEX
            PLA
            PHA
            JSR     OUTBYTE
STOBJBYT    LDA     OSTORE          ; .OS?
            BEQ     SKIPSTOR
            PLA
            STA     (REL,X)
INCPCREL    JSR     INCPC
            JSR     INCREL
            RTS
;
; Print PC and -
;
PRPC        LDA     PC+1
            JSR     OUTBYTE
            LDA     PC
            JSR     OUTBYTE
            LDA     #'-'            ;
            JSR     OUTCHAR
            RTS
;
SKIPSTOR    PLA
            CLV                     ; V=0: always jump
            BVC     INCPCREL
;
; Pass 3: directives (HEXDEC <> 0) do not count for PC
;
P3STORE     PLA
            JSR     STINRBUF
            LDA     HEXDEC
            BNE     RDIRSTRD
            JSR     INCPC
            JMP     RBUFULL
;
RDIRSTRD    DEC     HEXDEC
RBUFULL     LDA     RECPOINT
            CMP     #$FF            ; buffer full?
            BCS     PUTRBUFR
            RTS
;
PUTRBUFR    JSR     PUTRBUF
;
; New record in the buffer, it starts with the load address
;
RESETRBUF   STX     RECPOINT
            LDA     PC
            JSR     STINRBUF
            LDA     PC+1
            JSR     STINRBUF
            RTS
;
ENPASS2     BEQ     NOLA
;
; >LABELS: print the label file, number of errors, last PC and REL
;
LABELS      JSR     EXLA
NOLA        JSR     CLRSPR
            JSR     PRERRORS
            JSR     PRPCREL
            JMP     MONLOOP
;
; Print the error count
;
PRERRORS    LDA     ERRORS+1
            JSR     OUTBYTE
            LDA     ERRORS
            JMP     OUTBYTE
;
; Print ,PC,REL
;
PRPCREL     LDA     #','
            JSR     OUTCHAR
            LDA     PC+1
            JSR     OUTBYTE
            LDA     PC
            JSR     OUTBYTE
            LDA     #','
            JSR     OUTCHAR
            LDA     REL+1
            JSR     OUTBYTE
            LDA     REL
            JMP     OUTBYTE
;
; Make the label file empty (STEND0 writes the end mark)
;
SPRESSTST   LDA     STST
            STA     SPRES
            LDA     STST+1
            STA     SPRES+1
            RTS
;
; List the source line for an error message, also when the listing is off
;
PRASLNER    TYA
            PHA
            JMP     PRSUPR
;
; List the source line behind the object code, if it was not listed yet
;
PRASLIN     TYA
            PHA
            LDA     PASS
            CMP     #$01
            BNE     ASLNPRNTD
            LDA     TLIST
            BEQ     ASLNPRNTD
PRSUPR      LDA     LN2BOUT
            BEQ     ASLNPRNTD
            LDY     LNINDEX
            LDA     MACEXPAND
            BNE     ASLNPRNTD
TO16        INY
            JSR     OUTSP
            CPY     #$10
            BCC     TO16
            LDY     LINELEN
            JSR     PRFIRST
            JSR     OUTSP
            JSR     PRCRT
ASLNPRNTD   STX     LNINDEX
            PLA
            TAY
            STX     LN2BOUT
            RTS
;
; Add the label at CRT,Y to the label file with value PC
; !!!NAME (macro) and ...NAME (label in a macro) get a sequence number in place of
; the 2nd and 3rd character, so the same name can be used again
; Out: C=0 ok, SCRAT0 = label entry.  C=1 error
;
NEWLABEL    LDA     SPRES
            STA     SAVEM
            LDA     SPRES+1
            STA     SAVEM+1
            LDA     MACEXPAND
            BEQ     NLMDEF
            JSR     MACDEF
            BNE     NLMLAB
            CLC
            RTS
;
NLMLAB      JSR     MACLAB
            BNE     NLNORM
            JSR     SETMSEQ
            JMP     NLSTSEQ
;
NLMDEF      JSR     MACDEF
            BNE     NLNORM
            JSR     PRASLIN
            LDA     #$00
            STA     CRT+1,Y
            STA     CRT+2,Y
            LDA     MGFLAG
            BNE     NLSTSEQ
            JSR     SETFSEQ
NLSTSEQ     STY     SAVEY
            JSR     STLABADR
            LDX     SAVEY
            JSR     STLABCH
            JSR     STLABCH
            JSR     STLABCH
            JMP     NLSTLAB
;
NLNORM      STY     SAVEY
            JSR     STLABADR
            LDX     SAVEY
NLSTLAB     LDA     CRT,X
            CMP     #'@'
            BCC     NLILLCH
NLCHAR1     JSR     STLABCH
            LDA     CRT,X
            CMP     #$20
            BEQ     NLLAST
            LDA     MACEXPAND
            BEQ     NLNXTCH
            LDA     CRT,X
            CMP     #')'
            BEQ     NLLAST
NLNXTCH     LDA     CRT,X
            JSR     TSTLABCH
            BCC     NLCHAR1
NLILLCH     JSR     STEND0
            LDX     #$00
            JSR     ERR.C           ;ILLEGAL CHAR IN LABEL
            SEC
            RTS
;
NLLAST      LDA     (SPRES),Y
            ORA     #$80
            STA     (SPRES),Y
            SEC
            TYA
            ADC     SPRES
            STA     SPRES
            LDX     #$00
            TXA
            ADC     SPRES+1
            STA     SPRES+1
            CMP     STEN+1
            BEQ     SOVFLW
            BCS     SOVFLW1         ; 65C02 SOVFLW
;
; Search the new label: if it is not the last one in the file it is a duplicate
;
NLDUP       JSR     STEND0
            LDY     SAVEY
            JSR     EVLABEX
            LDA     SCRAT0+1
            PHA
            LDA     SCRAT0
            PHA
            JSR     NXTLABSK
            JSR     GETFRSTCH
            BEQ     NLOK
            PLA
            STA     SCRAT0
            PLA
            STA     SCRAT0+1
            JSR     ERR.6           ;DULPLICATE LABEL
            JMP     OLDSPRES
;
NLOK        PLA
            STA     SCRAT0
            PLA
            STA     SCRAT0+1
            LDY     SAVEY
            CLC
            RTS
;
SOVFLW      LDA     SPRES
            CMP     STEN
            BCC     NLDUP
SOVFLW1     JSR     ERR.E
OLDSPRES    LDA     SAVEM
            STA     SPRES
            LDA     SAVEM+1
            STA     SPRES+1
            JSR     STEND0
            LDY     SAVEY
            SEC
            RTS
;
; Write the end mark of the label file at SPRES+2
;
STEND0      LDA     #$00
            LDY     #$02
            STA     (SPRES),Y
            RTS
;
; Z=1 if there is !!! at CRT,Y
;
MACDEF      LDA     CRT,Y
            CMP     #'!'
MACCMP23    BNE     RETM
            CMP     CRT+1,Y
            BNE     RETM
            CMP     CRT+2,Y
;
RETM        RTS
;
; Z=1 if there is ... at CRT,Y
;
MACLAB      LDA     CRT,Y
            CMP     #$2E
            JMP     MACCMP23
;
; Put the file sequence number behind the !
;
SETFSEQ     LDA     FILESEQ
            STA     CRT+1,Y
            LDA     FILESEQ+1
            STA     CRT+2,Y
            RTS
;
; Put the macro sequence number behind the .
;
SETMSEQ     LDA     MACSEQ
            STA     CRT+1,Y
            LDA     MACSEQ+1
            STA     CRT+2,Y
            RTS
;
; Store PC as value of the new label
;
STLABADR    LDY     #$00
            LDA     PC
            STA     (SPRES),Y
            LDA     PC+1
            INY
            STA     (SPRES),Y
            RTS
;
; Store the next character of the new label
;
STLABCH     LDA     CRT,X
            INY
            STA     (SPRES),Y
            INX
            RTS
;
; SCRAT0 = next label. Skips the sequence number, it can have bit 7 set
;
NXTLABSK    LDY     #$02
            LDA     (SCRAT0),Y
            CMP     #'.'
            BEQ     SKIPSEQ
            CMP     #'!'
            BNE     NOSEQ
SKIPSEQ     JSR     INCSCR0
            JSR     INCSCR0
            JSR     INCSCR0
NOSEQ       JSR     NXTLILA
            RTS
;
; Evaluate an expression: terms with + and -
; In : Y = index in CRT
; Out: PROCADDRS = value, ADDPAD = number of undefined labels, EXT = number of
;      internal labels.  Z=1 if a space follows, A = character that follows
;
GETOPER     STX     EXT
            CPY     #$50
            BCC     GETOPRDO
            JSR     ERR.A
            RTS
;
GETOPRDO    STX     PROCADDRS
            STX     PROCADDRS+1
            STX     ADDPAD
            JMP     ADDGET
;
GOTIT       LDA     CRT,Y
            CMP     #'+'
            BEQ     ADD
            CMP     #'-'
            BEQ     SUBTR
            CMP     #$20
            RTS
;
ADD         INY
ADDGET      JSR     EVLABEX
            BCS     ADDDO
            INC     ADDPAD
ADDDO       CLC
            LDA     ADDRS
            ADC     PROCADDRS
            STA     PROCADDRS
            LDA     ADDRS+1
            ADC     PROCADDRS+1
            STA     PROCADDRS+1
            JMP     GOTIT
;
SUBTR       INY
            JSR     EVLABEX
            BCS     SUBTRDO
            INC     ADDPAD
SUBTRDO     SEC
            LDA     PROCADDRS
            SBC     ADDRS
            STA     PROCADDRS
            LDA     PROCADDRS+1
            SBC     ADDRS+1
            STA     PROCADDRS+1
            JMP     GOTIT
;
; Evaluate one term: %binary, decimal, $hex, = (PC) or a label
; In : Y = index in CRT
; Out: C=1 ADDRS = value, Y = index after the term.  C=0 label undefined
;      SYMBOLIC <> 0 if it is a label, SCRAT0 = label entry
;
EVLABEX     JSR     SR0STST
            STX     SYMBOLIC
            STY     SCRAT3
            STX     ADDRS
            STX     ADDRS+1
            LDA     CRT,Y
            CMP     #'%'
            BNE     EVTSTDEC
EVBINEX     INY
            LDA     CRT,Y
            CMP     #'0'
            BEQ     EVBIN0
            CMP     #'1'
            BEQ     EVBIN1
            SEC
            RTS
;
EVBIN0      CLC
            BCC     EVBININ
;
EVBIN1      SEC
EVBININ     ROL     ADDRS
            ROL     ADDRS+1
            JMP     EVBINEX
;
EVTSTDEC    JSR     EVDEC
            BCS     EVDECEX
            LDA     CRT,Y
            JMP     EVTSTHX
;
; Decimal: go to the last digit, then add from right to left
;
EVDECEX     INY
            LDA     CRT,Y
            JSR     EVDEC
            BCS     EVDECEX
            TYA
            PHA
EVDECCNT    DEY
            LDA     CRT,Y
            STY     SAVE
            JSR     EVDEC
            BCC     EVDECOK
            BEQ     EVDECNXT
            TAY
EVDECCONV   LDA     DECTABL,X
            CLC
            ADC     ADDRS
            STA     ADDRS
            LDA     DECTABH,X
            ADC     ADDRS+1
            STA     ADDRS+1
            DEY
            BNE     EVDECCONV
EVDECNXT    LDY     SAVE
            INX
            CPX     #$05
            BNE     EVDECCNT
EVDECOK     PLA
            TAY
            LDX     #$00
            SEC
            RTS
;
DECTABL     .BYTE   $01,$0A,$64,$E8,$10
DECTABH     .BYTE   $00,$00,$00,$03,$27
;
; C=1 and A = value if A is a decimal digit
;
EVDEC       CMP     #'0'
            BCC     EVNODEC
            CMP     #':'
            BCC     DECIM
EVNODEC     CLC
            RTS
;
DECIM       AND     #$0F
            SEC
            RTS
;
EVTSTHX     CMP     #'$'
            BEQ     EVHEXEX
            CMP     #'='
            BEQ     EVPC
;
; Search a label in the label file
;
EVSYM       LDX     SCRAT3
            LDY     #$02
            LDA     (SCRAT0),Y
            CMP     #'/'
            BNE     EVTABEND1
            INY
EVTABEND1   LDA     (SCRAT0),Y
            BEQ     EVTABEND
            JMP     EVMSEQ
;
; Not found: skip the name, error 8 except in pass 1
;
EVTABEND    LDX     #$00
            LDY     SCRAT3
EVSKLAB     INY
            LDA     CRT,Y
            JSR     TSTLABCH
            BCC     EVSKLAB
            CMP     #'!'
            BEQ     EVNEST
            CMP     #'.'
            BNE     EVTSTP2
EVNEST      LDA     MACSRCH
            BNE     EVSKLAB
            LDA     MACEXPAND
            BNE     EVSKLAB
EVTSTP2     LDA     PASS
            BEQ     EVNOTOK
            JSR     ERR.8           ;UNDEFINED LABEL
EVNOTOK     CLC
            RTS
;
EVPC        LDA     PC
            STA     ADDRS
            LDA     PC+1
            STA     ADDRS+1
            INY
            SEC
            RTS
;
EVHEXEX     LDX     #ADDRS-TXST
            INY
            JSR     PARM
            LDA     SCRAT2
            BNE     EVOK
            JSR     ERR.D
            CLC
            RTS
;
; Compare the name with a label file entry
;
EVCOMP      LDA     (SCRAT0),Y
            PHP
            AND     #$7F
            CMP     CRT,X
            BNE     EVNOMATCH
            INX
            INY
            PLP
            BPL     EVCOMP
            TXA
            TAY
            LDA     CRT,Y
            JSR     TSTLABCH
            BCS     EVSYMEQ
            BCC     EVTONXT
;
EVNOMATCH   PLP
EVTONXT     LDX     #$00
            JSR     NXTLABSK
            CLV
            BVC     EVSYM
;
; Label found
;
EVSYMEQ     TYA
            TAX
            LDY     #$00
            LDA     (SCRAT0),Y
            STA     ADDRS
            INY
            LDA     (SCRAT0),Y
            STA     ADDRS+1
            INY
            LDA     (SCRAT0),Y
            CMP     #'/'
            BEQ     EVEXT
            INC     EXT
EVEXT       TXA
            TAY
            LDX     #$00
            INC     SYMBOLIC
EVOK        SEC
            RTS
;
; Evaluate the operand, error A if it is not followed by a space
;
OPERTST     JSR     GETOPER
            BNE     OPER1
            RTS
;
OPER1       JSR     ERR.A           ;ERR IN OR NO OPERAND
            RTS
;
; C=0 if A is allowed in a label
;
TSTLABCH    CMP     #'.'
            BCC     BADLACHA
            CMP     #'='
            BEQ     BADLACHA
            CMP     #'{'
            BCC     LABCHAOK
BADLACHA    SEC
LABCHAOK    RTS
;
; Print the label file in 3 columns, without the labels of macros
;
EXLA        LDY     #MESLABS-MESERROR
            JSR     MESSAGE
            JSR     SR0STST
LAPRALL     STX     DC
            JSR     OUTCR
LAEND       LDY     #$02
            LDA     (SCRAT0),Y
            BNE     LANORM
            JSR     OUTCR
            RTS
;
LANORM      JSR     CRTTXTLIN
            LDA     CRT
            CMP     #'!'
            BEQ     LANXT
            CMP     #'.'
            BNE     LAPRONE
LANXT       JSR     NXTLABSK
            JMP     LAEND
;
LAPRONE     TYA
            CLC
            ADC     DC
            STA     DC
            JSR     PRCRT
            LDA     #'='
            JSR     OUTCHAR
            JSR     PRFIRST
            JSR     NXTLABSK
            LDY     DC
LACOL       LDY     DC
            JSR     OUTSP
            INY
            STY     DC
            CPY     #$12            ; next column?
            BEQ     LAEND
            CPY     #$24
            BEQ     LAEND
            BCS     LAPRALL         ; 3 columns: new line
            BNE     LACOL
;
; >PASS: do pass 2 by hand, after a source from tape
;
PASS1       JSR     TOLINES
            STX     HEXDEC
            JMP     EXPASS2
;
; Labels in a macro and macro names only match when the sequence number is the same
;
EVMSEQ      LDA     (SCRAT0),Y
            CMP     #'.'
            BNE     EVFSEQ1
            LDA     MACEXPAND
            BEQ     EVTONXT1
            INY
            LDA     (SCRAT0),Y
            CMP     MACSEQ
            BNE     EVTONXT1
            INY
            LDA     (SCRAT0),Y
            CMP     MACSEQ+1
            BNE     EVTONXT1
            LDA     CRT,X
            CMP     #'.'
            BNE     EVTONXT1
            BEQ     EVMACSRCH
EVFSEQ1     CMP     #'!'
            BNE     EVMSRCH
            INY
            LDA     (SCRAT0),Y
            BNE     EVFSEQ
            INY
            LDA     (SCRAT0),Y
            BEQ     EVFSEQOK
            DEY
            LDA     (SCRAT0),Y
EVFSEQ      CMP     FILESEQ
            BNE     EVTONXT1
            INY
            LDA     (SCRAT0),Y
            CMP     FILESEQ+1
            BNE     EVTONXT1
EVFSEQOK    LDA     MACSRCH
            BEQ     EVMACSRCH
            BNE     EVMACDEF
EVMSRCH     LDA     MACSRCH
            BNE     EVTONXT1
            LDA     CRT,X
            CMP     #'.'
            BEQ     EVTONXT1
            CMP     #'!'
            BNE     EVCOMP1
EVTONXT1    JMP     EVTONXT
;
EVMACSRCH   INX
            INX
            INX
EVMACDEF    INY
EVCOMP1     JMP     EVCOMP
;
; Tape 0 1 device off KIM-1
;
; Tape motors: deck 0 = record, deck 1 = play. Bit 1 = motor on
;
TD0OFF      LDA     CPORT
            AND     #$FE
            STA     CPORT
            RTS
;
TD1OFF      LDA     CPORT
            AND     #$FD
            STA     CPORT
            RTS
;
; Tape device 0 1 on KIM-1
;
TD0ON       LDA     CPORT
            ORA     #$01
            STA     CPORT
            RTS
;
TD1ON       LDA     CPORT
            ORA     #$02
            STA     CPORT
            RTS
;
; >OFF n: tape motor off
;
OFF         LDX     #FIRST-TXST
            JSR     GETDECPARM
            LDA     FIRST
            BNE     TSTTD1
            JSR     TD0OFF
            JMP     MONLOOP1
;
TSTTD1      CMP     #$01
            BEQ     TD1OFF1
ERR161      JMP     ERR.16
;
TD1OFF1     JSR     TD1OFF
            JMP     MONLOOP1
;
; >ON n: tape motor on
;
ON          LDX     #FIRST-TXST
            JSR     GETDECPARM
            LDA     FIRST
            BNE     TSTTD11
            JSR     TD0ON
            JMP     MONLOOP1
;
TSTTD11     CMP     #$01
            BNE     ERR161          ;ILLEGAL TAPEDECK NR
            JSR     TD1ON
            JMP     MONLOOP1
;
; Wait 8, 4, 2 or 1 times 0.37 second (at 1 MHz)
;
DELAY8T     JSR     DELAY4T
DELAY4T     JSR     DELAY2T
DELAY2T     JSR     DELAYT
DELAYT      LDX     #$60            ; 160 times 256 loops
            STX     DELAY1
            STX     DELAY2
DELAYON     INC     DELAY1
            BNE     DELAYON
            INC     DELAY2
            BNE     DELAYON
            LDX     #$00
            RTS
;
; Motor 1 on and wait
;
TD1ONW      JSR     TD1ON
            JSR     DELAYT
            RTS
;
; Motor 0 on and wait 3 seconds, for the leader
;
TD0ONW      JSR     TD0ON
            JSR     DELAY8T
            RTS
;
TD1OFW      JSR     DELAYT
            JSR     TD1OFF
            RTS
;
TD0OFW      JSR     DELAYT
            JSR     TD0OFF
            RTS
;
; Print character A on terminal, and on the printer if >HARD SET.  Keeps X and Y
;
OUTCHAR     PHA
            STY     SAVEY
            STX     SAVEX
            LDA     PRINTCTL
            BEQ     NOHARDCP
            PLA
HALAYOUT1   PHA
            JSR     HALAYOUT
NOHARDCP    PLA
            JSR     PRBRKTST
            LDY     SAVEY
            LDX     SAVEX
            CLD
            RTS
;
; Read a character, handles the control keys.  Keeps X and Y
;
INSAVXY     STY     SAVEY
            STX     SAVEX
            JSR     INTSTCHR
            LDY     SAVEY
            LDX     SAVEX
            CLD
            RTS
; New line
;
OUTCR       LDA     #$0D
            JMP     OUTCHAR
;
OUT2SP      JSR     OUTSP
OUTSP       LDA     #' '
            JSR     OUTCHAR
            RTS
;
; Print A as 2 hex digits
;
OUTBYTE     PHA
            LSR     A
            LSR     A
            LSR     A
            LSR     A
            JSR     OUTNIBBLE
            PLA
            JSR     OUTNIBBLE
            RTS
;
OUTNIBBLE   AND     #$0F
            ORA     #$30
            CMP     #':'
            BCC     NODEC
            ADC     #$06            ; C=1: adds 7
NODEC       JSR     OUTCHAR
            RTS
;
; .RC: relocator off
;
RC          LDA     #$6F            ; directive: relocator off
            JMP     P3RDIR
;
; Get a line number and find that line
;
GPLNGE      LDX     #FIRST-TXST
            JSR     GETDECPARM
PXFEOF      STY     SAVE
            JSR     FINDLNGE
            LDY     SAVE
            RTS
;
; >GET Fx y: read files from tape 1 or disk until file x is loaded or the end mark is found
;
GET         JSR     GPARMS
GGOTIT      LDA     HFILENO
            CMP     #$EE            ; end mark?
            BEQ     GEOF
            LDA     LOADNO
            BEQ     GTRYAGN
            JMP     MONLOOP
;
GTRYAGN     JSR     GHFILE
            JMP     GGOTIT
;
GEOF        JSR     TXTEND0
            JMP     MONLOOP
;
; Where to load: after clearing the text, at the end (APPEND) or at line y
;
GPARMS      JSR     GETFILNO
            JSR     GETCRTUP
            CMP     #' '
            BNE     GAPP
GCLEAR      JSR     TXTCLEAR
            CLC
            BCC     GSA
;
GAPP        CMP     #'A'
            BNE     GSRCHSA
GSA         LDA     TPRES
            STA     SCRAT0
            LDA     TPRES+1
            STA     SCRAT0+1
            CLC
            BCC     GHFILE
;
GSRCHSA     JSR     GPLNGE
;
; Read one file at SCRAT0: first the header, then the data
; The data is read but not stored if it is not the file we want
;
GHFILE      JSR     TD1ONW
            JSR     TADSHFADS
            STA     LOADNO
            JSR     LOADER
            BNE     GLOADERR
            LDA     SCRAT0
            STA     TSTART
            LDA     SCRAT0+1
            STA     TSTART+1
            SEC
            LDA     HEND
            SBC     HSTART
            PHA
            LDA     HEND+1
            SBC     HSTART+1
            TAX
            PLA
            STA     PROCADDRS
            CLC
            ADC     SCRAT0
            STA     TEND
            TXA
            STA     PROCADDRS+1
            ADC     SCRAT0+1
            STA     TEND+1
            LDA     #$00
            STA     LOADNO
            LDA     FILENO
            BEQ     GDOLOAD
            CMP     HFILENO
            BNE     GAFILE
GDOLOAD     INC     LOADNO
            LDA     TEND+1
            CMP     TXEN+1
            BCC     GAFILE
            BNE     GTXTOVFLW
            LDA     TEND
            CMP     TXEN
            BCC     GAFILE
GTXTOVFLW   LDA     #$01
            STA     TERM
            LDX     #$00
            JMP     ERR.F           ;TEXT FILE OVRFLW
;
GAFILE      JSR     LOADER
            BNE     GLOADERR
            LDX     #$00
            JSR     GLOADED
            JSR     TD1OFW
            JSR     PRFILINFO
            RTS
;
GLOADERR    LDX     #$00
            LDA     LOADNO
            BEQ     GNTFATAL
            STA     TERM
GNTFATAL    JSR     TXTEND0
            JSR     ERR.17
            RTS
;
; TSTART, TEND = address of the file header.  Out: A = 1
;
TADSHFADS   LDA     #HFILENO&$FF
            STA     TSTART
            LDA     #HEND+2&$FF
            STA     TEND
            LDA     #$01
            STA     TSTART+1
            STA     TEND+1
            RTS
;
; >PUT Fw x y: write text to tape 0 or disk.  PUT X writes an end mark ($EE)
;
PUT         JSR     TOLINES
            JSR     HFLTXTADS
            JSR     GETCRTUP
            CMP     #$20
            BEQ     PUTITRETM
            CMP     #'X'
            BNE     PFILNO
            LDA     #$EE            ; end mark
            STA     FILENO
            STA     FIRST+1
            JSR     PXFEOF
            INY
            BNE     PSA
PFILNO      JSR     GETFILNO
            CPY     #$50
            BCS     PUTITRETM
            JSR     GPLNGE
PSA         LDA     SCRAT0
            STA     HSTART
            LDA     SCRAT0+1
            STA     HSTART+1
            JSR     NXTLETTER
            LDX     #FIRST-TXST
            JSR     GETDECPARM
            LDY     #$02
            LDA     (SCRAT0),Y      ; end of text?
            BEQ     PEA
            JSR     LNNRLESS
            BCS     PEA
            BPL     PEA
            JSR     NXTLILA
PEA         LDA     SCRAT0
            STA     HEND
            LDA     SCRAT0+1
            STA     HEND+1
PUTITRETM   JSR     PUTIT
            JMP     MONLOOP
;
; Write header and data
;
PUTHF       JSR     TADSHFADS
            LDA     FILENO
            STA     HFILENO
            JSR     PUTH
            LDY     #$03
PUTF        LDA     HSTART,Y
            STA     TSTART,Y
            DEY
            BPL     PUTF
PUTH        JSR     SAVER
            RTS
;
; File loaded: set the new end of the text file
;
GLOADED     LDA     LOADNO
            BEQ     GRET
            LDA     TEND
            STA     TPRES
            LDA     TEND+1
            STA     TPRES+1
            JSR     TXTEND0
GRET        RTS
;
; Print file number, length and addresses of the file
;
PRFILINFO   LDA     #'F'
            JSR     OUTCHAR
            LDA     HFILENO
            JSR     OUTBYTE
            JSR     OUT2SP
            LDA     PROCADDRS+1
            JSR     OUTBYTE
            LDA     PROCADDRS
            JSR     OUTBYTE
            LDA     LOADNO
            BEQ     PRNOADRS
            JSR     OUT2SP
            LDA     TSTART+1
            JSR     OUTBYTE
            LDA     TSTART
            JSR     OUTBYTE
            LDA     #$2D
            JSR     OUTCHAR
            LDA     TEND+1
            JSR     OUTBYTE
            LDA     TEND
            JSR     OUTBYTE
PRNOADRS    JSR     OUTCR
            RTS
;
; Copy the default memory areas.  In: X = 0
;
SETBNDS     LDA     DEFAULTS,X
            STA     TXST,X
            INX
            CPX     #$08
            BCC     SETBNDS
            LDA     DEFAULTS+8
            STA     PURECL
            LDA     DEFAULTS+9
            STA     PURECH
            LDX     #$00
;
; Empty label file
;
CLRLAB      JSR     SPRESSTST
            JMP     STEND0
;
; Default memory areas. The program uses up to 3 bytes after the end addresses
;
DEFAULTS    .WORD   TXTBEG          ; text file start
            .WORD   TXTLIM          ; text file end
            .WORD   LABBEG          ; label file start
            .WORD   LABLIM          ; label file end
            .WORD   RELBUF          ; relocatable buffer
; >EDIT n: the full screen editor, at line n
;
EDITOR      LDX     #FIRST-TXST
            JSR     GETDECPARM
            LDA     TPRES           ; text larger than the area after >SET?
            CMP     TXEN
            LDA     TPRES+1
            SBC     TXEN+1
            BCC     EDITOR0
            JMP     ERR.F
EDITOR0     LDX     #$03            ; text area, can be changed with >SET
EDITOR1     LDA     TXST,X
            STA     TXTB,X
            DEX
            BPL     EDITOR1
            LDA     FIRST
            STA     EDGO
            LDA     FIRST+1
            STA     EDGO+1
            JSR     EDITS
            LDA     TXTEN
            STA     TPRES
            LDA     TXTEN+1
            STA     TPRES+1
            JMP     MONLOOP
;
; Add 1 to the BCD counter ERRORS
;
INCERRORS   SED
            CLC
            LDA     ERRORS
            ADC     #$01
            STA     ERRORS
            LDA     ERRORS+1
            ADC     #$00
            STA     ERRORS+1
            CLD
            RTS
;
; Printer, 66 lines on a page with margins and page number.  In: A = character
; Put JSR to your printer routine in the 3 NOPs. For each new line it must return
; with A = $0A, otherwise lines are not counted. X and Y may be changed
;
HALAYOUT    NOP
            NOP
            NOP
            CMP     #$0A            ; LF?
            BNE     HARET
            INC     LINECNTR
            LDA     LINECNTR
            CMP     #4              ; heading?
            BEQ     HA36SP
            CMP     #$40            ; end of page?
            BNE     HARET
HASKTONXT   LDA     #$0A
            JSR     OUTCHAR
;
; Go to the next page
;
HAPAGE      LDA     LINECNTR
            CMP     #$3F
            BNE     HATST4
            LDA     #$0A
            BNE     HALAYOUT
HATST4      CMP     #$46            ; 66 lines further
            BNE     HASKTONXT
            LDA     #$04
            STA     LINECNTR
HA36SP      LDA     #$24            ; 36 spaces before the page number
            STA     DELAY1
HANXTSP     JSR     OUTSP
            DEC     DELAY1
            BNE     HANXTSP
            TYA
            PHA
            LDY     #MESPAGE-MESERROR
            JSR     MESSAGE
            PLA
            TAY
            LDA     PAGENUMB
            PHA
            JSR     OUTBYTE
            PLA
            SED
            CLC
            ADC     #$01
            CLD
            STA     PAGENUMB
            JSR     OUTCR
            JSR     OUTCR
HARET       RTS
;
; >HARD SET n, CLEAR or PAGE.  n = page number
;
HARD        JSR     GETCRTUP
            CMP     #'P'
            BEQ     HASKIPP
            STX     PRINTCTL
            CMP     #'S'
            BNE     HASEPGNR
            STX     LINECNTR
            INC     PRINTCTL
HASEPGNR    JSR     NXTWORD
            CPY     #80
            BCS     MONLOOP14
            LDX     #PAGENUMB-TXST
            JSR     GETDECPARM
MONLOOP14   JMP     MONLOOP1
;
HASKIPP     LDA     PRINTCTL
            BEQ     HASEPGNR
            TYA
            PHA
            JSR     HAPAGE
            PLA
            TAY
            JMP     HASEPGNR
; >SET ts te ls le bs: change the memory areas. Without parameters print them
; The text file is made empty if its start changes
;
SET         INC     PASS
            STX     HEXDEC
            CPY     #$50
            BCS     PRBOUNDS
NEWBOUNDS   TXA
            PHA
            LDX     #$00
            JSR     OPERTST
            PLA
            TAX
            LDA     PROCADDRS
            CPX     #$08
            BEQ     NEWRBUF
            STA     TXST,X
            INX
            LDA     PROCADDRS+1
            STA     TXST,X
            INX
            JSR     NXTLETTER
            CPY     #$50
            BCC     NEWBOUNDS
            BCS     SETDONE
;
NEWRBUF     STA     PURECL
            LDA     PROCADDRS+1
            STA     PURECH
SETDONE     LDX     #$00
            JSR     CLRLAB
            JSR     CHKTXST
;
; Print the memory areas and the present end of text and label file
;
PRBOUNDS    LDX     #$00
            JSR     OUTCR
PRBTXST     LDA     TXST+1,X
            JSR     OUTBYTE
            LDA     TXST,X
            JSR     OUTBYTE
            CPX     #$00
            BNE     PRB2SP
PRB         LDA     #'-'
            JSR     OUTCHAR
            JMP     PRBPRES
;
PRB2SP      CPX     #$04
            BEQ     PRB
            JSR     OUT2SP
PRBPRES     INX
            INX
            CPX     #$08
            BCC     PRBTXST
            LDA     PURECH
            JSR     OUTBYTE
            LDA     PURECL
            JSR     OUTBYTE
            JSR     OUTCR
            LDA     TPRES+1
            JSR     OUTBYTE
            LDA     TPRES
            JSR     OUTBYTE
            JSR     OUT2SP
            LDA     SPRES+1
            JSR     OUTBYTE
            LDA     SPRES
            JSR     OUTBYTE
            JSR     OUTCR
            JMP     MONLOOP
;
; >DUPLICATE Fw: copy files from tape 1 to 0 until file w or the end mark
;
DUPLCT      JSR     TOLINES
            JSR     GETFILNO
DUPLCT1     STX     FILENO
            JSR     GCLEAR
            LDA     HFILENO
            STA     FILENO
            CMP     #$EE
            BEQ     MONLOOP111
            CMP     LAST
            BEQ     MONLOOP111
            JSR     HFLTXTADS
            JSR     PUTIT
            JMP     DUPLCT1
;
MONLOOP111  JMP     MONLOOP
;
; File header = whole text file
;
HFLTXTADS   LDX     #$01
HFLNXT      LDA     TXST,X
            STA     HSTART,X
            LDA     TPRES,X
            STA     HEND,X
            DEX
            BPL     HFLNXT
            INX
            RTS
;
; >ENTER name: output to disk, without a name output to tape again
;
ENTER       STX     DISCO
            CPY     #80
            BCS     ENTER2
            INC     DISCO
ENTER2      JSR     ENTER1
            JMP     MONLOOP
;
ENTER1      JMP     (DISC1)
;
; >LOOKUP name: input from disk, without a name input from tape again
;
LOOKUP      STX     DISCI
            CPY     #$50
            BCS     LOOKUP2
            INC     DISCI
LOOKUP2     JSR     LOOKUP1
            JMP     MONLOOP
;
LOOKUP1     JMP     (DISC2)
;
; >DC string: pass a command to the disk operating system
;
DISCCOM     JSR     DISCCOM1
            JMP     MONLOOP
;
DISCCOM1    JMP     (DISCCVEC)
;
; Print A. After a CR test if a key is pressed: that is a break
; Warning: a key typed too early, during the CR, is taken as a break too.
; Then only ^Q (continue), ^O (continue without output) and the keys in INTSTCHR work
;
PRBRKTST    JSR     PRINTTSTO
            CMP     #$0D            ; CR
            BNE     RETPB
            JSR     BRKTST
            BCC     RETPB
            PHA
BROKEN      JSR     INTSTCHR
            CMP     #$0F            ; SI? (^O)
            BNE     GOON1
            LDA     #$0D            ; CR
            JSR     PRINT
            PLA
            RTS
;
GOON1       CMP     #$11            ; ^Q: continue
            BNE     BROKEN
            PLA
RETPB       RTS
;
; Print A if output is not suppressed. Control characters are printed as ^c
;
PRINTTSTO   AND     #$7F
            PHA
            LDA     SUPPRESS0
            BEQ     TESTCCHAR
            PLA
            RTS
;
TESTCCHAR   PLA
            PHA
            CMP     #$00            ; nul?
            BEQ     NOCCHAR
            CMP     #$1B            ; Escape
            BEQ     NOCCHAR
            CMP     #$0D            ; CR?
            BEQ     NOCCHAR
            CMP     #$0A            ; LF
            BEQ     NOCCHAR
            CMP     #$07            ; Bell?
            BEQ     NOCCHAR
            CMP     #$08            ; BS
            BEQ     NOCCHAR
            CMP     #$20            ; SP?
            BCS     NOCCHAR
            PHA
            LDA     #'^'            ;
            JSR     PRINT
            PLA
            CLC
            ADC     #$40
NOCCHAR     JSR     PRINT
            PLA
            RTS
;
; Read a character and handle the control keys
;   ^Z command loop  ^C monitor  ^Y jump to $0000  ^B jump to $0006 (BASIC)
;   ^O output off    ^T n switch tape motor n
;
INTSTCHR    LDA     #$00
            STA     SUPPRESS0
INAGN       JSR     INCHAR
            CMP     #$00            ; NUL?
            BEQ     INAGN
            CMP     #$1A            ; ^Z
            BNE     TSTC
            JMP     MONLOOP
;
TSTC        CMP     #$03
            BNE     TSTY
            JMP     BREAK
;
TSTY        CMP     #$19            ; EM? (^Y)
            BNE     TSTSTX
            LDX     #$00
            JSR     TOTEXT          ; not in the middle of a command
EXIT0000    JMP     NULVECTOR
;
TSTSTX      CMP     #$02            ; STX? (^B)
            BNE     TSTSI
            LDX     #$00
            JSR     TOTEXT
            JMP     BASVECTOR
;
TSTSI       CMP     #$0F            ; SI? ^O
            BNE     TSTDC4
            INC     SUPPRESS0
            RTS
;
TSTDC4      CMP     #$14            ; DC4? ^T?
            BNE     RET5
            JSR     INCHAR
            CMP     #'0'
            BEQ     TD0TGGL
            CMP     #'1'
            BNE     RET5
            LDA     CPORT           ; tape motor 1
            EOR     #$02
            STA     CPORT
            JMP     RETCAN
;
TD0TGGL     LDA     CPORT           ; tape motor 0
            EOR     #$01
            STA     CPORT
RETCAN      LDA     #$18            ; CAN (^X)
RET5        RTS
;
; Read a character from the terminal, the KIM-1 echoes in hardware
;
INCHAR      JSR     GETCH
            AND     #$7F
            RTS
;
; Not a 6502 instruction: conditional operator or macro call
;
IFPSEU1     LDX     #$00
            LDA     CRT+3,Y
            CMP     #$20
            BNE     MACRO1
            JSR     SRCHAT
MACRO1      LDA     #$01
            STA     MACSRCH
            JSR     EVLABEX
            BCS     MFOUND
ILLMNEM     JSR     ERR.2           ;ILLEGAL MNEMONIC
            JMP     ASGOON
;
; Macro name found, ADDRS = address of the .MD line.
; It must be before the line we are in now (TOP), otherwise error 20
;
MFOUND      LDA     SYMBOLIC
            BEQ     ILLMNEM
            LDA     CRT,Y
            CMP     #$20
            BEQ     MDEFD1
            JSR     ERR.2
            JMP     ASGOON
;
MDEFD1      LDA     TOP+1
            CMP     ADDRS+1
            BEQ     MDEFD22
            BCS     MPARMS1
MNOTDEFD    LDX     #$20
            JSR     ERR.0
            JMP     ASGOON
;
MDEFD22     LDA     TOP
            CMP     ADDRS
            BCC     MNOTDEFD
MPARMS1     LDA     ADDRS+1
            PHA
            LDA     ADDRS
            PHA
            STX     MACSRCH
            STX     CRTEX
            JSR     NXTWORD
            CPY     #80
            BCS     MCALLEXP
            CMP     #$3B            ; ';'
            BEQ     MCALLEXP
            CMP     #'('
            BEQ     MPARMIN
            JSR     ERR.A
            PLA
            PLA
            JMP     ASGOON
;
; Macro call: evaluate the parameters and keep them in CRTEX
; CRTEX = number of parameters, the values follow
;
MPARMIN     INY
MNXTPARM    JSR     NXTLETTER
            CPY     #$50
            BCS     MCALLEXP
            LDA     CRT,Y
            CMP     #')'
            BEQ     MCALLEXP
            TXA
            PHA
            LDX     #$00
            JSR     GETOPER
            PLA
            TAX
            LDA     PROCADDRS
            STA     CRTEX+1,X
            LDA     PROCADDRS+1
            INX
            STA     CRTEX+1,X
            INX
            INC     CRTEX
            BNE     MNXTPARM
;
; Continue at the .MD line, its address goes on the stack.  Max 31 deep
;
MCALLEXP    LDX     #$00
            PLA
            STA     SCRAT0
            PLA
            STA     SCRAT0+1
            PHA
            LDA     SCRAT0
            PHA
            JSR     PRASLIN
            LDA     #$01
            STA     CALLEXP
            INC     MACEXPAND
            LDA     MACEXPAND
            CMP     #$20            ; 32 levels: stack full
            BCC     ASLINE1
            LDX     #$24
            STX     TERM            ; stop
            JMP     ERR.0           ;TOO MANY NESTED MACROS
;
ASLINE1     JMP     ASLINE
;
; Search 3 characters from CRT,Y in the table at ATCOND+X, address follows
; If found: does not return, jumps to the routine with X = 0, Y = next word
; Not found: X = 0, A = 0
;
SRCHAT      LDA     CRT,Y
            JSR     UPPERCASE
            CMP     ATCOND,X
            BNE     SRATNXT
            LDA     CRT+1,Y
            JSR     UPPERCASE
            CMP     ATCOND+1,X
            BNE     SRATNXT
            LDA     CRT+2,Y
            JSR     UPPERCASE
            CMP     ATCOND+2,X
            BNE     SRATNXT
            LDA     ATCOND+3,X
            STA     SCRAT3
            LDA     ATCOND+4,X
            STA     SCRAT4
            PLA
            PLA
            INY
            INY
            INY
            LDX     #$00
            JMP     EXPSEU
;
SRATNXT     INX
            INX
            INX
            INX
            INX
            LDA     ATCOND,X
            BNE     SRCHAT
            LDX     #$00
            RTS
;
; Tables for SRCHAT. A search goes on until the first 0, so a search from ATCOND
; also finds *** and .EN
;
ATCOND      .TEXT   "IFE"
            .WORD   IFE             ; assemble if = 0
            .TEXT   "IFN"
            .WORD   IFN             ; assemble if <> 0
            .TEXT   "IFP"
            .WORD   IFP             ; assemble if >= 0
            .TEXT   "IFM"
            .WORD   IFM             ; assemble if < 0
            .TEXT   "SET"
            .WORD   SETLABEL        ; SET label=expression
;
ATSTARS     .BYTE   $2A
            .BYTE   $2A
            .BYTE   $2A
            .WORD   STARS           ; *** end of conditional block
            .TEXT   ".EN"
            .WORD   EN              ; .EN  end of source
            .BYTE   $00
;
ATMEMDEN    .TEXT   ".ME"
            .WORD   MEINP           ; .ME ends the macro definition
            .TEXT   ".MD"
            .WORD   ILLNEST         ; .MD inside a macro definition
            .TEXT   ".EN"
            .WORD   EN              ; .EN  end of source
            .BYTE   $00
;
ATINDXY     .TEXT   ",X)"
            .WORD   INDX            ; (zp,X)
            .TEXT   "),Y"
            .WORD   INDY            ; (zp),Y
            .BYTE   $00
;
ATZXY       .TEXT   ",X "
            .WORD   ZEROX           ; zp,X
            .TEXT   ",Y "
            .WORD   ZEROY           ; zp,Y
            .BYTE   $00
;
ATAXY       .TEXT   ",X "
            .WORD   ABSX            ; abs,X
            .TEXT   ",Y "
            .WORD   ABSY            ; abs,Y
            .BYTE   $00
;
ATLABLH     .TEXT   "#L,"
            .WORD   IMMLABL         ; #L,label = low byte
            .TEXT   "#H,"
            .WORD   IMMLABH         ; #H,label = high byte
            .BYTE   $00
;
STARS       STX     CONDSUP
            JMP     ASGOON
;
MEINP       STX     MACSUPPRS
            JMP     ASGOON
;
ILLNEST     LDX     #$29
            JSR     ERR.0           ;ILL NESTED DEFINITION
            JMP     ASGOON
;
; Conditional assembly. IFGETOPER sets CONDSUP, it is cleared if the condition is true
;
IFE         JSR     IFGETOPER
            LDA     PROCADDRS
            BNE     ASGOON8
            LDA     PROCADDRS+1
            BNE     ASGOON8
IFNOSUPR    STX     CONDSUP
ASGOON8     JMP     ASGOON
;
IFN         JSR     IFGETOPER
            LDA     PROCADDRS
            BNE     IFNOSUPR
            LDA     PROCADDRS+1
            BEQ     ASGOON8
            BNE     IFNOSUPR
;
IFP         JSR     IFGETOPER
            LDA     PROCADDRS+1
            BMI     ASGOON9
            STX     CONDSUP
ASGOON9     JMP     ASGOON
;
IFM         JSR     IFGETOPER
            LDA     PROCADDRS+1
            BPL     ASGOONA
            STX     CONDSUP
ASGOONA     JMP     ASGOON
;
IFGETOPER   STY     CONDSUP
IFSGET      JSR     NXTLETTER
            JSR     OPERTST
            LDA     ADDPAD
            BEQ     IFSGOT
IFSERR      STY     TERM
            JSR     ERR.4           ;OPERAND UNDEFINED
IFSGOT      RTS
;
ES          STY     LSTEXPOB
            JMP     ASGOON
;
EC          STX     LSTEXPOB
            JMP     ASGOON
;
; SET label=expression: change the value of a label
;
SETLABEL    JSR     EVLABEX
            BCS     SETSYMB1
            JMP     IFSERR
;
SETSYMB1    LDA     SYMBOLIC
            BNE     SETOPR1
            LDX     #$2A
            JSR     ERR.0           ;MUST BE SYBOLIC (SET)
            JMP     ASGOON
;
SETOPR1     JSR     NXTLETTER
            LDA     CRT,Y
            CMP     #'='
            BEQ     SETLABEL1
            JSR     ERR.A
            JMP     ASGOON
;
SETLABEL1   LDA     SCRAT0+1
            PHA
            LDA     SCRAT0
            PHA
            INY
            JSR     IFSGET
            PLA
            STA     SCRAT0
            PLA
            STA     SCRAT0+1
            LDY     #$00
            LDA     PROCADDRS
            STA     (SCRAT0),Y
            LDA     PROCADDRS+1
            INY
            STA     (SCRAT0),Y
            JMP     ASGOON
;
; .MD in a definition: skip lines until .ME.  Pass 1 stores the address of this
; line in the label.  In a call: the parameters get their values
;
MD          LDA     MACEXPAND
            BEQ     MINPUT
            LDA     CALLEXP
            BNE     MEXPAND
            LDX     #$29            ; .MD inside a macro
            JSR     ERR.0
            JMP     ASGOON
;
MINPUT      INC     MACSUPPRS
            LDA     PASS
            BNE     ASGOONB
            LDY     #$00
            PLA
            STA     (SCRAT0),Y
            PLA
            PHA
            INY
            STA     (SCRAT0),Y
            DEY
            LDA     (SCRAT0),Y
            PHA
ASGOONB     JMP     ASGOON
;
; Macro call: new sequence number, dummy labels get the values from CRTEX
;
MEXPAND     INC     MACSEQ
            BNE     EXPPARMS1
            INC     MACSEQ+1
            BNE     EXPPARMS1
            LDX     #$2E
            JSR     ERR.0           ;MAC # OVRFLW
EXPPARMS1   STX     CALLEXP
            STX     MACSRCH
            LDA     CRTEX
            BEQ     EXPNOPARM
            LDA     CRT,Y
            CMP     #'('
            BEQ     EXPFETCH
EXPPRMERR   LDX     #$25
            JSR     ERR.0           ;MACRO PARM MISMATCH
EXME1       JMP     EXME
;
EXPFETCH    STX     SAVEX
            INY
EXPNXTPRM   JSR     NXTLETTER
            CMP     #$3B            ; ';'
            BEQ     EXPALL1
            CPY     #$50
            BCS     EXPALL1
            CMP     #')'
            BEQ     EXPALL1
            STY     SAVEY
            JSR     EVLABEX
            BCS     EXPACTUAL
            LDY     SAVEY
            JSR     NEWLABEL
            BCS     EXME1
EXPACTUAL   STY     SAVEY
            LDY     #$00
            LDX     SAVEX
            LDA     CRTEX+1,X
            STA     (SCRAT0),Y
            INX
            LDA     CRTEX+1,X
            INX
            INY
            STA     (SCRAT0),Y
            LDY     SAVEY
            STX     SAVEX
            LDX     #$00
            DEC     CRTEX
            BMI     EXPPRMERR
            JSR     COMP
            JMP     EXPNXTPRM
;
EXPALL1     LDA     CRTEX
            BNE     EXPPRMERR
ASGOONC     JMP     ASGOON
;
EXPNOPARM   LDA     CRT,Y
            CMP     #$3B            ; ';'
            BEQ     ASGOONC
            CPY     #$50
            BCS     ASGOONC
            BCC     EXPPRMERR
;
; .ME: end of a definition, or return from a macro call
;
ME          LDA     MACEXPAND
            BNE     EXME
            STX     MACSUPPRS
            JMP     ASGOON
;
EXME        STX     LN2BOUT
            DEC     MACEXPAND
            BMI     NOMDER
            BEQ     MRETURN
            DEC     MACSEQ          ; back to the sequence number of the calling macro
            LDA     MACSEQ
            CMP     #$FF
            BNE     MRETURN
            DEC     MACSEQ+1
MRETURN     PLA
            PLA
            JMP     ASGOON
;
NOMDER      STX     MACEXPAND
            LDX     #$2B
            JSR     ERR.0
            JMP     ASGOON
;
; break test
;
; Break test, called after each CR.  Out: C=1 if a key was pressed
; The start bit of a character makes bit 7 of SAD 0
;
BRKTST      BIT     SAD             ; look at KIM TTY input bit
            CLC                     ; clear carry, no break
            BMI     BRKRET          ; no break
BRKEND      BIT     SAD
            BPL     BRKEND          ; wait for end of break
            JSR     GETCH           ; get typed character and discard
            SEC                     ; Carry set: it was break
BRKRET      RTS
;
; Load TSTART..TEND from tape or disk.  Out: Z=1 if ok
;
LOADER      LDA     DISCI
            BEQ     TAPELOAD
            JSR     DISCLOAD
            RTS
;
DISCLOAD    JMP     (DISCIVEC)
;
TAPELOAD    JMP     LOADEXT
;
; Set the BRK vector to the KIM monitor, tape port bits 0, 1 and 3 to output
;
INIT        LDA     #KIMSAVE&$FF    ; load KIM IRQ/BRK vector
            STA     IRQVEC
            LDA     #KIMSAVE/256
            STA     IRQVEC+1
            LDA     CPORTD          ; tape motors off
            ORA     #$0B            ; motor 0, motor 1, tape out
            STA     CPORTD
            RTS
;
; Save TSTART..TEND to tape or disk
;
SAVER       LDA     DISCO
            BEQ     TAPESAVE
            JSR     DISCSAVE
            RTS
;
DISCSAVE    JMP     (DISCOVEC)
;
TAPESAVE    JMP     SAVEEXT
; Print A on the terminal, add a line feed to CR
;
PRINT       PHA
            JSR     OUTCH           ; KIM TTY in character
            PLA
            CMP     #$0D
            BNE     PRINTRET
            LDA     #$0A
            JSR     OUTCH
PRINTRET    RTS
;
;*****************************************************************
;
; From plain text to the format of ASSM/TED and back, in place
; In: X = 0.  Both do nothing if the text already has that format. Keep Y
;
; TOLINES first counts the lines, to see if there is room: each line gets 1 byte
; longer, an empty line 2, and 1 more if the last line has no CR. Then the text
; is moved up by that number + 2, and changed from the begin
; Error F no room   10 more than 9999 lines   12 line longer than 250
;
TOLINES     LDA     NUMF
            BEQ     TLBEGIN
            RTS
;
TLBEGIN     TYA
            PHA
            LDA     #$00
            STA     SCRAT0          ; Y is the low byte
            STA     SCRAT1          ; SCRAT1/2 = extra bytes
            STA     SCRAT2
            STA     FIRST
            STA     FIRST+1
            LDY     TXST
            LDA     TXST+1
            STA     SCRAT0+1
TLLINE      LDA     (SCRAT0),Y
            BEQ     TLCNTED
            JSR     NEXTNO
            BCS     TLMANY
            JSR     TLEXTRA
            LDX     #$04            ; length
            LDA     (SCRAT0),Y
            CMP     #$0D
            BNE     TLCHAR
            JSR     TLEXTRA         ; empty line
TLCHAR      LDA     (SCRAT0),Y
            BEQ     TLNOCR
            INX
            BEQ     TLLONG
            INY
            BNE     TLCHAR1
            INC     SCRAT0+1
TLCHAR1     CMP     #$0D
            BNE     TLCHAR
            BEQ     TLLINE
;
TLLONG      JMP     ERR.12          ; X = 0
TLMANY      JMP     ERR.10
TLFULL      JMP     ERR.F
;
TLNOCR      JSR     TLEXTRA
TLCNTED     LDX     #$00
            STY     TPRES
            LDA     SCRAT0+1
            STA     TPRES+1
            CLC                     ; new end
            TYA
            ADC     SCRAT1
            TAY
            LDA     TPRES+1
            ADC     SCRAT2
            BCS     TLFULL
            CPY     TXEN
            SBC     TXEN+1
            BCS     TLFULL
;
; Move up, from the end: SCRAT0 to SCRAT3, SAVE = number of pages, Y = rest
;
            SEC                     ; length, with the $00
            LDA     TPRES
            SBC     TXST
            TAY
            LDA     TPRES+1
            SBC     TXST+1
            STA     SAVE
            INY
            BNE     TLMOVE
            INC     SAVE
TLMOVE      LDA     TXST
            STA     SCRAT0
            CLC
            ADC     SCRAT1
            STA     SCRAT3
            LDA     TXST+1
            ADC     SCRAT2
            STA     SCRAT4
            CLC
            LDA     SCRAT3
            ADC     #$02
            STA     SCRAT3
            BCC     TLMOVE1
            INC     SCRAT4
TLMOVE1     LDA     SCRAT3          ; here the change starts
            PHA
            LDA     SCRAT4
            PHA
            CLC
            LDA     SAVE
            ADC     SCRAT4
            STA     SCRAT4
            CLC
            LDA     SAVE
            ADC     TXST+1
            STA     SCRAT0+1
            TYA
            BEQ     TLPAGE
TLCOPY      DEY
            LDA     (SCRAT0),Y
            STA     (SCRAT3),Y
            TYA
            BNE     TLCOPY
TLPAGE      LDA     SAVE
            BEQ     TLCHANGE
            DEC     SAVE
            DEC     SCRAT0+1
            DEC     SCRAT4
            JMP     TLCOPY
;
; Change line by line, SCRAT0 = plain text, SCRAT3 = result
;
TLCHANGE    JSR     SR0TXST
            JSR     SR0TO3
            PLA
            STA     SCRAT0+1
            PLA
            STA     SCRAT0
            STX     FIRST
            STX     FIRST+1
TLNEXT      LDY     #$00
            LDA     (SCRAT0),Y
            BEQ     TLDONE
            JSR     NEXTNO
            LDA     FIRST
            STA     (SCRAT3),Y
            INY
            LDA     FIRST+1
            STA     (SCRAT3),Y
            LDA     #$02
            JSR     ADDSCR3
            LDY     #$00
            LDA     (SCRAT0),Y
            CMP     #$0D
            BEQ     TLEMPTY
TLTEXT      STA     (SCRAT3),Y
            INY
            LDA     (SCRAT0),Y
            BEQ     TLMARK
            CMP     #$0D
            BNE     TLTEXT
TLMARK      PHA
            DEY
            LDA     (SCRAT3),Y
            ORA     #$80            ; last character
            STA     (SCRAT3),Y
            INY
            TYA
            JSR     ADDSCR3
            PLA
            BEQ     TLEOF           ; $00, no CR
TLSKIP      INY
TLEOF       TYA
            JSR     ADDSCR0
            JMP     TLNEXT
;
TLEMPTY     LDA     #$A0            ; a space
            STA     (SCRAT3),Y
            LDA     #$01
            JSR     ADDSCR3
            JMP     TLSKIP
;
TLDONE      LDA     SCRAT3
            STA     TPRES
            LDA     SCRAT4
            STA     TPRES+1
            JSR     TXTEND0
            INC     NUMF
            PLA
            TAY
TLRET       RTS
;
; One more extra byte, keeps X and Y
;
TLEXTRA     INC     SCRAT1
            BNE     TLRET
            INC     SCRAT2
            RTS
;
; To plain text. It stops at TPRES if the end mark is lost
;
TOTEXT      LDA     NUMF
            BEQ     TLRET
            TYA
            PHA
            JSR     SR0TXST
            JSR     SR0TO3
TTLINE      LDA     SCRAT0
            CMP     TPRES
            LDA     SCRAT0+1
            SBC     TPRES+1
            BCS     TTDONE
            JSR     GETFRSTCH
            BEQ     TTDONE
            LDA     #$02            ; skip the line number
            JSR     ADDSCR0
            LDY     #$00
TTCHAR      LDA     (SCRAT0),Y
            BMI     TTLAST
            STA     (SCRAT3),Y
            INY
            BNE     TTCHAR
            BEQ     TTDONE          ; damaged
;
TTLAST      AND     #$7F
            CPY     #$00
            BNE     TTLAST1
            CMP     #' '            ; only a space: empty line
            BNE     TTLAST1
            INY
            TYA
            JSR     ADDSCR0
            LDY     #$00
            BEQ     TTCR
TTLAST1     STA     (SCRAT3),Y
            INY
            TYA
            JSR     ADDSCR0
TTCR        LDA     #$0D
            STA     (SCRAT3),Y
            INY
            TYA
            JSR     ADDSCR3
            JMP     TTLINE
;
TTDONE      STX     NUMF
            JSR     TXTENDP
            PLA
            TAY
            RTS
;
; Search the end of the plain text and set TPRES. CR LF and LF become CR
; Text without $00 before the end of the area: made empty.  In: X = 0
;
TXTSCAN     JSR     SR0TXST
            JSR     SR0TO3
            STX     SAVE            ; last character
TSNEXT      LDA     SCRAT0
            CMP     TXEN
            LDA     SCRAT0+1
            SBC     TXEN+1
            BCS     TSEMPTY
            LDY     #$00
            LDA     (SCRAT0),Y
            AND     #$7F
            BEQ     TXTENDP
            CMP     #$0A
            BNE     TSSTORE
            LDA     SAVE
            CMP     #$0D
            BEQ     TSLF            ; LF after CR
            LDA     #$0D
            STA     (SCRAT3),Y
            JSR     ADDONE3
TSLF        LDA     #$0A
            BNE     TSSKIP
TSSTORE     STA     (SCRAT3),Y
            PHA
            JSR     ADDONE3
            PLA
TSSKIP      STA     SAVE
            JSR     INCSCR0
            JMP     TSNEXT
;
TSEMPTY     JMP     TXTCLEAR
;
; The plain text ends at SCRAT3
;
TXTENDP     LDA     SCRAT3
            STA     TPRES
            LDA     SCRAT4
            STA     TPRES+1
            TXA
            TAY
            STA     (TPRES),Y
TXTOLD      LDA     TXST
            STA     OLDTXST
            LDA     TXST+1
            STA     OLDTXST+1
            RTS
;
; Make the text empty if the start of the text area was changed
;
CHKTXST     LDA     TXST
            CMP     OLDTXST
            BNE     TSEMPTY
            LDA     TXST+1
            CMP     OLDTXST+1
            BNE     TSEMPTY
            RTS
;
; SCRAT3/4 = SCRAT0
;
SR0TO3      LDA     SCRAT0
            STA     SCRAT3
            LDA     SCRAT0+1
            STA     SCRAT4
            RTS
;
; Add A to SCRAT0 or SCRAT3/4.  Keep Y
;
ADDSCR0     CLC
            ADC     SCRAT0
            STA     SCRAT0
            BCC     ADDRET
            INC     SCRAT0+1
ADDRET      RTS
;
ADDONE3     LDA     #$01
ADDSCR3     CLC
            ADC     SCRAT3
            STA     SCRAT3
            BCC     ADDRET
            INC     SCRAT4
            RTS
;
; Next line number in FIRST, BCD.  C=1 after 9999
;
NEXTNO      SED
            SEC
            LDA     FIRST
            ADC     #$00
            STA     FIRST
            LDA     FIRST+1
            ADC     #$00
            STA     FIRST+1
            CLD
            RTS
;
; Number the lines of a file from tape or disk from 1.  In: SCRAT0 = start
;
RNUM        LDX     #$00
            STX     FIRST
            STX     FIRST+1
RNUM1       JSR     GETFRSTCH
            BEQ     ADDRET
            JSR     NEXTNO
            LDY     #$00
            LDA     FIRST
            STA     (SCRAT0),Y
            INY
            LDA     FIRST+1
            STA     (SCRAT0),Y
            JSR     NXTLILA
            JMP     RNUM1
;
NUMF        .BYTE   $00             ; <>0: the text has the format of ASSM/TED
INITF       .BYTE   $00             ; $A5: the variables are filled in
OLDTXST     .WORD   $0000           ; start of the text area when TPRES was set
;
;*****************************************************************
;
;  KIMEDIT, the full screen editor. The same as KIMEDIT.ASM, which
;  can also be used in other programs, except ^W: that one saves to
;  another address.
;
;  The text: ASCII, each line ends with CR ($0D), after the last
;  character there is a $00. While editing the text has a gap at
;  the cursor, after ^W and ^Q it is in one piece.
;  Lines can be 240 characters, the screen moves sideways.
;  The cursor keys may send VT100 codes (ESC [ A) or the WordStar
;  codes, like the console of the KIM-1 Simulator.
;
;*****************************************************************
;
;  Address table of CHKADR
;
CHKTAB  .WORD   MAEORG,EDLAST ;this program
TXTB    .WORD   TXTBEG       ;text area, filled in by EDITOR
TXTE    .WORD   TXTLIM
CLPB    .WORD   CLPBEG       ;cut and paste area
CLPE    .WORD   CLPLIM
TXTEN   .WORD   TXTBEG       ;out: address of the $00 after the text
KGET    JMP     KIMIN        ;read a character, no echo, keeps X, Y
KPUT    JMP     KIMOUT       ;print a character, keeps A, X, Y
;
; --------------------------------------------------------------
;  KIMIN   read a character in A without echo
;  KIMOUT  print A
;  The routines of the KIM change Y
; --------------------------------------------------------------
KIMIN   TYA
        PHA
        TXA
        PHA
        LDA     SBD          ;echo off
        AND     #$FE
        STA     SBD
        JSR     GETCH
        AND     #$7F
        STA     IOSAV
        LDA     SBD          ;echo on
        ORA     #$01
        STA     SBD
        JMP     IORET
KIMOUT  STA     IOSAV
        TYA
        PHA
        TXA
        PHA
        LDA     IOSAV
        JSR     OUTCH
IORET   PLA
        TAX
        PLA
        TAY
        LDA     IOSAV
        RTS
;
; --------------------------------------------------------------
;  EDITS   the editor. EDGO = line to start at, BCD, 0 = the first
; --------------------------------------------------------------
EDITS   CLD
        LDX     #ZPLEN-1     ;save page zero
EDSAV   LDA     EDZP,X
        STA     ZPSAV,X
        DEX
        BPL     EDSAV
        LDA     #$00         ;clear the variables
        LDX     #VAREND-VARS-1
EDCLR   STA     VARS,X
        DEX
        BPL     EDCLR
        JSR     CLRED        ;empty text
        JSR     SCRINI
        JSR     OPNOLD       ;text in memory
        LDA     EDGO
        STA     CNT
        LDA     EDGO+1
        STA     CNT+1
        ORA     CNT
        BEQ     EDMAIN
        JSR     CLIN0        ;go to line EDGO
EDMAIN  JSR     UPDATE       ;screen up to date
        LDA     KEY
        STA     LASTK
        JSR     GETKEY
        STA     KEY
        LDA     MSGF         ;a message is replaced after a key
        BEQ     EDM1
        LDA     #$02
        STA     MSGF
EDM1    LDA     ROW
        STA     OLDROW
        LDA     ROW+1
        STA     OLDROW+1
        JSR     DOKEY
        LDA     QUITF
        BEQ     EDMAIN
;
        JSR     TOBOT        ;close the gap
        LDY     #$00
        TYA
        STA     (GAPLO),Y
        LDA     GAPLO
        STA     TXTEN
        LDA     GAPLO+1
        STA     TXTEN+1
        LDA     #SEXIT&$FF   ;normal screen
        LDX     #SEXIT/256
        JSR     PRSTR
        LDX     #ZPLEN-1     ;restore page zero
EDRES   LDA     ZPSAV,X
        STA     EDZP,X
        DEX
        BPL     EDRES
        RTS
;
; --------------------------------------------------------------
;  DOKEY   execute KEY
; --------------------------------------------------------------
DOKEY   LDA     KEY
        BMI     DOK1
        CMP     #$7F
        BEQ     DOK1
        CMP     #$20
        BCC     DOK1
        JMP     INSCH        ;a character
DOK1    LDX     #$00
DOK2    LDY     KEYTAB,X
        BEQ     DOK4         ;end of the table
        TYA
        CMP     KEY
        BEQ     DOK3
        INX
        INX
        INX
        BNE     DOK2
DOK3    LDA     KEYTAB+1,X
        STA     TMP
        LDA     KEYTAB+2,X
        STA     TMP+1
        JMP     (TMP)
DOK4    RTS
;
;  key, routine
;
KEYTAB  .BYTE   KUP
        .WORD   CUP
        .BYTE   $05          ;^E
        .WORD   CUP
        .BYTE   KDOWN
        .WORD   CDOWN
        .BYTE   $18          ;^X
        .WORD   CDOWN
        .BYTE   KLEFT
        .WORD   CLEFT
        .BYTE   $13          ;^S
        .WORD   CLEFT
        .BYTE   KRIGHT
        .WORD   CRIGHT
        .BYTE   $04          ;^D
        .WORD   CRIGHT
        .BYTE   KHOME
        .WORD   CHOME
        .BYTE   $01          ;^A
        .WORD   CHOME
        .BYTE   KEND
        .WORD   CEND
        .BYTE   $1A          ;^Z
        .WORD   CEND
        .BYTE   KPGUP
        .WORD   CPGUP
        .BYTE   $15          ;^U
        .WORD   CPGUP
        .BYTE   KPGDN
        .WORD   CPGDN
        .BYTE   $10          ;^P
        .WORD   CPGDN
        .BYTE   KTOP
        .WORD   CTOP
        .BYTE   $14          ;^T
        .WORD   CTOP
        .BYTE   KBOT
        .WORD   CBOT
        .BYTE   $19          ;^Y
        .WORD   CBOT
        .BYTE   $08          ;^H
        .WORD   CBS
        .BYTE   $7F          ;Backspace on many terminals
        .WORD   CBS
        .BYTE   KDEL
        .WORD   CDEL
        .BYTE   KINS
        .WORD   COVER
        .BYTE   $0A          ;^J
        .WORD   COVER
        .BYTE   $0D          ;Return
        .WORD   CENTER
        .BYTE   $09          ;Tab
        .WORD   CTAB
        .BYTE   $02          ;^B
        .WORD   CMARK
        .BYTE   $03          ;^C
        .WORD   CCOPY
        .BYTE   $0B          ;^K
        .WORD   CCUT
        .BYTE   $16          ;^V
        .WORD   CPASTE
        .BYTE   $06          ;^F
        .WORD   CFIND
        .BYTE   $07          ;^G
        .WORD   CNEXT
        .BYTE   $12          ;^R
        .WORD   CREPL
        .BYTE   $0E          ;^N
        .WORD   CNEW
        .BYTE   $17          ;^W
        .WORD   CSAVE
        .BYTE   $0F          ;^O
        .WORD   CLOAD
        .BYTE   $0C          ;^L
        .WORD   CLINE
        .BYTE   $11          ;^Q
        .WORD   CQUIT
        .BYTE   $00          ;end, room for 85 keys
;
; --------------------------------------------------------------
;  GETKEY  read a key in A. Cursor keys are ESC [ or ESC O, up to
;          two numbers and a letter or ~. SHIFT <> 0 with Shift
; --------------------------------------------------------------
GETKEY  LDA     #$00
        STA     SHIFT
        STA     PAR1
        STA     PAR2
        JSR     KGET
        CMP     #$1B
        BEQ     GETK0
        RTS
GETK0   JSR     KGET
        CMP     #'['
        BEQ     GETK1
        CMP     #'O'
        BNE     GETKEY       ;unknown, ignore
GETK1   JSR     KGET
        CMP     #$3B         ;second number
        BNE     GETK2
        LDA     PAR2
        STA     PAR1
        LDA     #$00
        STA     PAR2
        INC     SHIFT        ;two numbers
        BNE     GETK1
GETK2   CMP     #'0'
        BCC     GETKEY
        CMP     #':'
        BCS     GETK3
        AND     #$0F
        LDX     PAR2
        BEQ     GETKD
        LDA     #$09         ;two digits: function keys, not used
GETKD   STA     PAR2
        BPL     GETK1
GETK3   STA     KEY
        LDX     SHIFT        ;one number: PAR2 to PAR1
        BNE     GETK4
        LDA     PAR2
        STA     PAR1
        STX     PAR2
GETK4   LDA     PAR2         ;2 = Shift, 5 = Ctrl, 6 = both
        LDY     #$00
        CMP     #$02
        BEQ     GETK5
        CMP     #$06
        BNE     GETK6
GETK5   INY
GETK6   STY     SHIFT
        LDX     #GETKTE-GETKTB-2
        LDA     KEY
        CMP     #'~'
        BNE     GETK7
        LDA     PAR1         ;ESC [ number ~
GETK7   CMP     GETKTB,X
        BEQ     GETK8
        DEX
        DEX
        BPL     GETK7
        JMP     GETKEY       ;unknown, ignore
GETK8   LDA     PAR2
        CMP     #$05         ;Ctrl
        LDA     GETKTB+1,X
        BCC     GETK9
        CMP     #KHOME
        BEQ     GETKC
        CMP     #KEND
        BNE     GETK9
GETKC   CLC                  ;KHOME, KEND to KTOP, KBOT
        ADC     #KTOP-KHOME
GETK9   RTS
GETKTB  .BYTE   'A',KUP,'B',KDOWN,'C',KRIGHT,'D',KLEFT
        .BYTE   'H',KHOME,'F',KEND
        .BYTE   1,KHOME,7,KHOME,4,KEND,8,KEND
        .BYTE   2,KINS,3,KDEL,5,KPGUP,6,KPGDN
GETKTE
;
; --------------------------------------------------------------
;  Text. The cursor is at the gap, so moving the cursor moves
;  characters over the gap.
;
;  FWD     move over the next character, in A. C=1 at the end
;  BACK    move back over a character, in A. C=1 at the begin
;  Both keep X and count lines in ROW
; --------------------------------------------------------------
FWD     JSR     ATEND
        BCS     FWD3
        LDY     #$00
        LDA     (GAPHI),Y
        STA     (GAPLO),Y
        INC     GAPHI
        BNE     FWD1
        INC     GAPHI+1
FWD1    JSR     INCLO
        CMP     #$0D
        BNE     FWD2
        INC     ROW
        BNE     FWD2
        INC     ROW+1
FWD2    CLC
FWD3    RTS
;
BACK    JSR     DELLO
        BCS     BACK2
        PHA
        LDA     GAPHI
        BNE     BACK1
        DEC     GAPHI+1
BACK1   DEC     GAPHI
        PLA
        STA     (GAPHI),Y
BACK2   RTS
;
;  DELLO   delete the character before the cursor, returns it in
;          A, Y = 0. C=1 at the begin
DELLO   LDA     GAPLO
        CMP     TXTB
        BNE     DELL1
        LDA     GAPLO+1
        CMP     TXTB+1
        BEQ     DELL4        ;C=1
DELL1   LDA     GAPLO
        BNE     DELL2
        DEC     GAPLO+1
DELL2   DEC     GAPLO
        LDY     #$00
        LDA     (GAPLO),Y
        CMP     #$0D
        BNE     DELL3
        PHA
        LDA     ROW
        BNE     DELL5
        DEC     ROW+1
DELL5   DEC     ROW
        PLA
DELL3   CLC
DELL4   RTS
;
INCLO   INC     GAPLO
        BNE     INCLO1
        INC     GAPLO+1
INCLO1  RTS
;
;  PUTTXT  insert A before the cursor. C=1 if the text is full.
;          One byte stays free for the $00 at the end. Keeps X
PUTTXT  PHA
        SEC
        LDA     GAPHI
        SBC     GAPLO
        TAY
        LDA     GAPHI+1
        SBC     GAPLO+1
        BNE     PUTT1
        CPY     #$02
        BCS     PUTT1
        PLA
        SEC
        RTS
PUTT1   PLA
        LDY     #$00
        STA     (GAPLO),Y
        JSR     INCLO
        CMP     #$0D
        BNE     PUTT2
        INC     ROW
        BNE     PUTT2
        INC     ROW+1
PUTT2   CLC
        RTS
;
;  ATEND   C=1 if the cursor is at the end of the text
;  ATEOL   C=1 if it is at the end of a line. Both keep X
ATEND   LDA     GAPHI
        CMP     TXTE
        BNE     ATEND1
        LDA     GAPHI+1
        CMP     TXTE+1
        BEQ     ATEND2       ;C=1
ATEND1  CLC
ATEND2  RTS
ATEOL   JSR     ATEND
        BCS     ATEOL1
        LDY     #$00
        LDA     (GAPHI),Y
        CMP     #$0D
        BEQ     ATEOL1       ;C=1
        CLC
ATEOL1  RTS
;
;  TOTOP, TOBOT, TOPOS  move the cursor to the begin, to the end or
;          to position SAVPOS (as LPTR). Faster than FWD and BACK
TOPOS   LDA     GAPLO
        CMP     SAVPOS
        LDA     GAPLO+1
        SBC     SAVPOS+1
        BCC     TOPOS1       ;forward
        LDA     SAVPOS
        LDX     SAVPOS+1
        JMP     MOVBCK
TOPOS1  LDA     SAVPOS       ;add the gap
        ADC     GAPHI        ;C = 0
        TAY
        LDA     SAVPOS+1
        ADC     GAPHI+1
        TAX
        TYA
        SEC
        SBC     GAPLO
        TAY
        TXA
        SBC     GAPLO+1
        TAX
        TYA
        JMP     MOVFWD
TOBOT   LDA     TXTE
        LDX     TXTE+1
;
;  MOVFWD  forward until GAPHI = A, X
MOVFWD  STA     LIMIT
        STX     LIMIT+1
        LDY     #$00
MOVF1   LDA     GAPHI
        CMP     LIMIT
        BNE     MOVF2
        LDA     GAPHI+1
        CMP     LIMIT+1
        BEQ     MOVF9
MOVF2   LDA     (GAPHI),Y
        STA     (GAPLO),Y
        CMP     #$0D
        BEQ     MOVF5
MOVF3   INC     GAPHI
        BNE     MOVF4
        INC     GAPHI+1
MOVF4   INC     GAPLO
        BNE     MOVF1
        INC     GAPLO+1
        BNE     MOVF1
MOVF5   INC     ROW
        BNE     MOVF3
        INC     ROW+1
        JMP     MOVF3
MOVF9   RTS
;
TOTOP   LDA     TXTB
        LDX     TXTB+1
;
;  MOVBCK  back until GAPLO = A, X
MOVBCK  STA     LIMIT
        STX     LIMIT+1
        LDY     #$00
MOVB1   LDA     GAPLO
        CMP     LIMIT
        BNE     MOVB2
        LDA     GAPLO+1
        CMP     LIMIT+1
        BEQ     MOVF9
        LDA     GAPLO
MOVB2   TAX                  ;low byte
        BNE     MOVB3
        DEC     GAPLO+1
MOVB3   DEC     GAPLO
        LDA     GAPHI
        BNE     MOVB4
        DEC     GAPHI+1
MOVB4   DEC     GAPHI
        LDA     (GAPLO),Y
        STA     (GAPHI),Y
        CMP     #$0D
        BNE     MOVB1
        LDA     ROW
        BNE     MOVB5
        DEC     ROW+1
MOVB5   DEC     ROW
        JMP     MOVB1
;
;  CLRED   make the text empty
CLRED   LDA     TXTB
        STA     GAPLO
        LDA     TXTB+1
        STA     GAPLO+1
        LDA     TXTE
        STA     GAPHI
        LDA     TXTE+1
        STA     GAPHI+1
        LDA     #$00
        STA     ROW
        STA     ROW+1
        STA     MARKON
        LDA     #$01
        STA     FULL
        RTS
;
;  OPNOLD  find the $00 after the text in the text area, cursor
;          to the begin. C=1 and an empty text if there is none
OPNOLD  LDA     TXTB
        STA     PTR
        LDA     TXTB+1
        STA     PTR+1
        LDY     #$00
OPN1    LDA     PTR
        CMP     TXTE
        BNE     OPN2
        LDA     PTR+1
        CMP     TXTE+1
        BEQ     OPN4         ;C=1
OPN2    LDA     (PTR),Y
        BEQ     OPN3
        JSR     INCPTR
        JMP     OPN1
OPN3    LDA     PTR
        STA     GAPLO
        LDA     PTR+1
        STA     GAPLO+1
        JSR     TOTOP
        LDA     #$00
        STA     ROW
        STA     ROW+1
        CLC
OPN4    RTS
;
INCPTR  INC     PTR
        BNE     INCP1
        INC     PTR+1
INCP1   RTS
;
;  GETP    next character of the text at PTR in A, skips the gap.
;          C=1 at the end of the text. Keeps X
GETP    LDA     PTR
        CMP     GAPLO
        BNE     GETP1
        LDA     PTR+1
        CMP     GAPLO+1
        BNE     GETP1
        LDA     GAPHI
        STA     PTR
        LDA     GAPHI+1
        STA     PTR+1
GETP1   LDA     PTR
        CMP     TXTE
        BNE     GETP2
        LDA     PTR+1
        CMP     TXTE+1
        BEQ     GETP3        ;C=1
GETP2   LDY     #$00
        LDA     (PTR),Y
        JSR     INCPTR
        INC     LPTR
        BNE     GETP4
        INC     LPTR+1
GETP4   CLC
GETP3   RTS
;
;  PTRCUR  PTR, LPTR = cursor
PTRCUR  LDA     GAPLO
        STA     PTR
        STA     LPTR
        LDA     GAPLO+1
        STA     PTR+1
        STA     LPTR+1
        RTS
;
;  PTRBCK  PTR, LPTR one back, before the gap only. Character in A,
;          C=1 at the begin. Keeps X
PTRBCK  LDA     PTR
        CMP     TXTB
        BNE     PTRB1
        LDA     PTR+1
        CMP     TXTB+1
        BEQ     PTRB3        ;C=1
PTRB1   LDA     PTR
        BNE     PTRB2
        DEC     PTR+1
        DEC     LPTR+1
PTRB2   DEC     PTR
        DEC     LPTR
        LDY     #$00
        LDA     (PTR),Y
        CLC
PTRB3   RTS
;
;  CALCOL  COL = column of the cursor (at most MAXCOL)
;          PTR = begin of the line. C=1 if it is the first line
CALCOL  JSR     PTRCUR
        LDX     #$00
CALC1   JSR     PTRBCK
        BCS     CALC3
        CMP     #$0D
        BEQ     CALC2
        CPX     #MAXCOL
        BEQ     CALC1
        INX
        BNE     CALC1
CALC2   JSR     INCPTR
        CLC
CALC3   STX     COL
        RTS
;
;  LINABV  A = number of lines above the cursor line, at most A
LINABV  STA     CNT
        JSR     PTRCUR
        LDX     #$00
LINA1   CPX     CNT
        BEQ     LINA2
        JSR     PTRBCK
        BCS     LINA2
        CMP     #$0D
        BNE     LINA1
        INX
        BNE     LINA1
LINA2   TXA
        RTS
;
; --------------------------------------------------------------
;  Screen
;
;  PRSTR   print the string at A (low), X (high), ended by $00
;          $01-$04 in it print an address: TXTB, TXTEN, SAVADR,
;          SAVEND
; --------------------------------------------------------------
PRSTR   STA     PRSLD+1      ;no page zero: also used after EDRES
        STX     PRSLD+2
        TYA
        PHA
        LDY     #$00
PRSLD   LDA     $FFFF,Y
        BEQ     PRS9
        CMP     #$05
        BCC     PRS2
        JSR     KPUT
PRS1    INY
        BNE     PRSLD
PRS9    PLA
        TAY
        RTS
PRS2    ASL     A            ;address
        TAX
        LDA     PRSADR-2,X
        STA     PRSHI+1
        LDA     PRSADR-1,X
        STA     PRSHI+2
        LDX     #$01
        JSR     PRSHI
        DEX
        JSR     PRSHI
        JMP     PRS1
PRSHI   LDA     $FFFF,X
PRBYT   PHA                  ;print A as two hex digits
        LSR     A
        LSR     A
        LSR     A
        LSR     A
        JSR     PRSNIB
        PLA
        AND     #$0F
PRSNIB  CMP     #$0A
        BCC     PRSN1
        ADC     #$06         ;C = 1
PRSN1   ADC     #$30
        JMP     KPUT
PRSADR  .WORD   TXTB,TXTEN,SAVADR,SAVEND
;
;  ESCAP   print ESC [
ESCAP   LDA     #$1B
        JSR     KPUT
        LDA     #'['
        JMP     KPUT
;
;  ESCK    clear up to the end of the line
ESCK    JSR     ESCAP
        LDA     #'K'
        JMP     KPUT
;
;  GOTO    cursor to row A, column X (from 0)
GOTO    PHA
        JSR     ESCAP
        PLA
        JSR     DECOUT
        LDA     #$3B
        JSR     KPUT
        TXA
        JSR     DECOUT
        LDA     #'H'
        JMP     KPUT
;
;  DECOUT  print A+1 decimal, 1-99. Keeps X
DECOUT  CLC
        ADC     #$01
        LDY     #'0'-1
        SEC
DECO1   INY
        SBC     #10
        BCS     DECO1
        ADC     #10+'0'
        CPY     #'0'
        BEQ     DECO2
        PHA
        TYA
        JSR     KPUT
        PLA
DECO2   JMP     KPUT
;
;  GOCUR   screen cursor to the text cursor
GOCUR   SEC
        LDA     COL
        SBC     LEFTC
        TAX
        LDA     ROW
        JMP     GOTO
;
;  REGION  scroll the rows A-TXROWS only. NOREG all text rows
REGION  PHA
        JSR     ESCAP
        PLA
        JSR     DECOUT
        LDA     #SREG&$FF
        LDX     #SREG/256
        JMP     PRSTR
NOREG   LDA     #$00
        BEQ     REGION
;
;  SETREV  reverse video on (A<>0) or off, if it is not already.
;          Keeps X
SETREV  CMP     REVON
        BEQ     SETR2
        STA     REVON
        JSR     ESCAP
        LDA     REVON
        BEQ     SETR1
        LDA     #'7'
        JSR     KPUT
SETR1   LDA     #'m'
        JMP     KPUT
SETR2   RTS
;
;  SCRINI  prepare the screen
SCRINI  LDA     #SINIT&$FF
        LDX     #SINIT/256
        JSR     PRSTR
        LDA     #$00
        STA     REVON
        JSR     NOREG
;
;  STATUS  help on the last row
STATUS  LDX     #$02         ;INS or OVR in the text
        LDA     OVERF
        BEQ     STAT1
        LDX     #$05
STAT1   LDY     #$02
STAT2   LDA     MINSOV,X
        STA     MHELPM,Y
        DEX
        DEY
        BPL     STAT2
        LDA     #MHELP&$FF
        LDX     #MHELP/256
        JSR     MSGOUT
        LDA     #$00
        STA     MSGF
        RTS
;
;  MSGOUT  print string A, X on the last row
MSGOUT  PHA
        TXA
        PHA
        LDA     #TXROWS
        LDX     #$00
        JSR     GOTO
        LDA     #$01
        STA     MSGF
        JSR     SETREV
        PLA
        TAX
        PLA
        JSR     PRSTR
        LDA     #$00
        STA     NOGO
        JSR     SETREV
        JMP     ESCK
;
;  SETSEL  SELLO, SELHI = selection. Nothing: both 0
SETSEL  LDA     #$00
        STA     SELLO
        STA     SELLO+1
        STA     SELHI
        STA     SELHI+1
        LDA     MARKON
        BEQ     SETS2
        LDA     MARK         ;MARK before the cursor?
        CMP     GAPLO
        LDA     MARK+1
        SBC     GAPLO+1
        BCS     SETS1
        LDA     MARK
        STA     SELLO
        LDA     MARK+1
        STA     SELLO+1
        LDA     GAPLO
        STA     SELHI
        LDA     GAPLO+1
        STA     SELHI+1
        RTS
SETS1   LDA     GAPLO
        STA     SELLO
        LDA     GAPLO+1
        STA     SELLO+1
        LDA     MARK
        STA     SELHI
        LDA     MARK+1
        STA     SELHI+1
SETS2   RTS
;
;  INSEL   A = 1 if LPTR is in the selection, else 0. Keeps X
INSEL   LDA     LPTR
        CMP     SELLO
        LDA     LPTR+1
        SBC     SELLO+1
        BCC     INSEL1       ;before it
        LDA     LPTR
        CMP     SELHI
        LDA     LPTR+1
        SBC     SELHI+1
        BCS     INSEL1       ;after it
        LDA     #$01
        RTS
INSEL1  LDA     #$00
        RTS
;
;  DRWLIN  print the line at PTR, from its begin, on the screen row
;          of the cursor
;  DRWRST  X = column of PTR: print the rest of the line. C=1 if
;          nothing was printed
DRWLIN  LDX     #$00
DRWRST  LDA     #$00
        STA     DRAWN
DRWL1   JSR     INSEL
        STA     TMP
        JSR     GETP
        BCS     DRWL8        ;end of the text
        STA     TMP+1
        CPX     #$FF         ;more than 255 columns
        BEQ     DRWL3
        TXA                  ;in the window?
        SEC
        SBC     LEFTC
        BCC     DRWL3
        CMP     #WIDTH
        BCS     DRWL3
        LDA     TMP
        JSR     SETREV
        LDA     TMP+1
        CMP     #$0D
        BEQ     DRWL4
        CMP     #$20         ;control characters as a dot
        BCC     DRWL5
        CMP     #$7F
        BCC     DRWL6
DRWL5   LDA     #'.'
DRWL6   JSR     KPUT
        STA     DRAWN
DRWL3   LDA     TMP+1
        CMP     #$0D
        BEQ     DRWL8
        CPX     #$FF
        BEQ     DRWL1
        INX
        BNE     DRWL1
DRWL4   LDA     TMP          ;selected CR: reverse space
        BEQ     DRWL8
        LDA     #' '
        JSR     KPUT
        STA     DRAWN
DRWL8   LDA     #$00
        JSR     SETREV
        JSR     ESCK
        CLC
        LDA     DRAWN
        BNE     DRWL9
        SEC
DRWL9   RTS
;
;  SEEK    PTR = begin of the line on screen row A
SEEK    STA     TMP
        JSR     PTRCUR
        LDA     ROW
        SEC
        SBC     TMP
        BCC     SEEK3        ;below the cursor
        TAX
        INX                  ;number of CRs to find
SEEK1   JSR     PTRBCK
        BCS     SEEK9
        CMP     #$0D
        BNE     SEEK1
        DEX
        BNE     SEEK1
        JSR     INCPTR
        INC     LPTR
        BNE     SEEK9
        INC     LPTR+1
SEEK9   RTS
SEEK3   EOR     #$FF         ;TMP - ROW
        TAX
        INX
SEEK4   JSR     GETP
        BCS     SEEK9
        CMP     #$0D
        BNE     SEEK4
        DEX
        BNE     SEEK4
        RTS
;
;  DRWROW  print the screen rows A up to and including X
DRWROW  STA     DROW
        STX     DLAST
        JSR     SETSEL
        LDA     DROW
        JSR     SEEK
        LDA     DROW
        LDX     #$00
        JSR     GOTO
DRWR1   JSR     DRWLIN
        LDA     DROW
        CMP     DLAST
        BCS     DRWR2
        INC     DROW
        LDA     #$0D         ;next row
        JSR     KPUT
        LDA     #$0A
        JSR     KPUT
        BNE     DRWR1
DRWR2   LDA     #$00
        STA     NOGO
        RTS
;
;  CLIP    signed row A (low), X (high) to a row on the screen in A
CLIP    CPX     #$00
        BMI     CLIP1
        BNE     CLIP2
        CMP     #TXROWS
        BCC     CLIP3
CLIP2   LDA     #TXROWS-1
CLIP3   RTS
CLIP1   LDA     #$00
        RTS
;
;  DRWRNG  print the rows between row A, X (signed) and the cursor
DRWRNG  JSR     CLIP
        PHA
        LDA     ROW
        LDX     ROW+1
        JSR     CLIP
        STA     TMP
        PLA
        CMP     TMP
        BCS     DRWN1
        LDX     TMP
        JMP     DRWROW
DRWN1   TAX
        LDA     TMP
        JMP     DRWROW
;
;  SETROW  the cursor line comes on row A: ROW, MROW and OLDROW
;          change with the screen
SETROW  SEC
        SBC     ROW
        STA     TMP
        LDA     #$00
        SBC     ROW+1
        STA     TMP+1
        LDX     #$04
SETRW1  CLC
        LDA     ROW,X
        ADC     TMP
        STA     ROW,X
        LDA     ROW+1,X
        ADC     TMP+1
        STA     ROW+1,X
        DEX
        DEX
        BPL     SETRW1
        RTS
;
; --------------------------------------------------------------
;  UPDATE  bring the screen up to date after a command
;    FULL   <>0: all rows
;    BELOW  <>0: from the cursor row to the end
;    LINEF  <>0: the cursor row
;    MARKON <>0: the rows between the old and the new cursor row
;    NOGO   <>0: the screen cursor is already right
; --------------------------------------------------------------
UPDATE  JSR     CALCOL
        LDA     COL          ;in the window?
        SEC
        SBC     LEFTC
        BCC     UPD1
        CMP     #WIDTH
        BCC     UPD3
UPD1    LDA     COL          ;no, other LEFTC
        CMP     #WIDTH
        BCS     UPD2
        LDA     #40          ;gives 0
UPD2    SEC
        SBC     #40
        STA     LEFTC
        LDA     #$01
        STA     FULL
UPD3    LDA     ROW+1        ;row on the screen?
        BMI     UPD5
        BNE     UPD6
        LDA     ROW
        CMP     #TXROWS
        BCC     UPD7
        BNE     UPD6
        LDA     FULL
        BNE     UPD6
        LDA     #TXROWS-1    ;one below: scroll up
        LDX     #$00
        JSR     GOTO
        LDA     #$0A         ;LF: the console of the KIM-1 Simulator
        JSR     KPUT         ;ignores the region in ESC D
        LDA     #TXROWS-1
UPD4    STA     TMP1
        JSR     SETROW
        LDA     TMP1
        TAX
        JSR     DRWROW
        JMP     UPD8
UPD5    AND     ROW          ;one above: scroll down
        CMP     #$FF
        BNE     UPD6
        LDA     FULL
        BNE     UPD6
        LDX     #$00
        JSR     GOTO0
        LDA     #'M'
        JSR     ESCCH
        LDA     #$00
        BEQ     UPD4
UPD6    LDA     #TXROWS/2    ;far away: cursor in the middle
        BNE     UPD6A
UPD7    LDA     FULL
        BEQ     UPD8
        LDA     ROW
UPD6A   JSR     LINABV
        JSR     SETROW
        LDA     #$00
        LDX     #TXROWS-1
        BNE     UPD10
UPD8    LDA     BELOW
        BEQ     UPD9
        LDA     ROW
        LDX     #TXROWS-1
        BNE     UPD10
UPD9    LDA     MARKON
        BEQ     UPD9A
        LDA     SELDON       ;already done by CLEFT, CRIGHT?
        BNE     UPD11
        LDA     OLDROW
        LDX     OLDROW+1
        JSR     DRWRNG
        JMP     UPD11
UPD9A   LDA     LINEF
        BEQ     UPD11
        LDA     ROW
        TAX
UPD10   JSR     DRWROW
UPD11   LDA     KEEPG        ;column for up and down
        BNE     UPD12
        LDA     COL
        STA     GOAL
UPD12   LDA     MSGF         ;help back
        CMP     #$02
        BNE     UPD13
        JSR     STATUS
UPD13   LDA     NOGO
        BNE     UPD14
        JSR     GOCUR
UPD14   LDA     #$00
        STA     FULL
        STA     BELOW
        STA     LINEF
        STA     SELDON
        STA     KEEPG
        STA     NOGO
        RTS
;
GOTO0   LDA     #$00
        JMP     GOTO
;
;  ESCCH   print ESC and A
ESCCH   PHA
        LDA     #$1B
        JSR     KPUT
        PLA
        JMP     KPUT
;
BEEP    LDA     #$07
        JMP     KPUT
;
; --------------------------------------------------------------
;  Commands that move the cursor
;
;  PREMOV  Shift starts a selection. A cursor key without Shift
;          ends a selection that was made with Shift
; --------------------------------------------------------------
PREMOV  LDA     SHIFT
        BEQ     PREM1
        LDA     MARKON
        BNE     PREM2
        LDA     #$01
        STA     SHSEL
        JMP     SETMRK
PREM1   LDA     MARKON
        BEQ     PREM2
        LDA     SHSEL
        BEQ     PREM2
        JMP     DROPSL
PREM2   RTS
;
SETMRK  LDA     GAPLO
        STA     MARK
        LDA     GAPLO+1
        STA     MARK+1
        LDA     ROW
        STA     MROW
        LDA     ROW+1
        STA     MROW+1
        LDA     #$01
        STA     MARKON
        RTS
;
;  DROPSL  end the selection, print its rows normal
DROPSL  LDA     MARKON
        BEQ     DROPS1
        LDA     #$00
        STA     MARKON
        LDA     MROW
        LDX     MROW+1
        JSR     DRWRNG
        JMP     GOCUR
DROPS1  RTS
;
CLEFT   JSR     PREMOV
        JSR     BACK
        BCS     CLEFT9
        CMP     #$0D
        BEQ     CLEFT9
        LDX     MARKON       ;selecting: print this character again
        BEQ     CLEFT9
        LDA     COL
        CMP     #MAXCOL
        BCS     CLEFT9
        CMP     LEFTC
        BEQ     CLEFT9       ;C=1 or equal: window moves
        JSR     SETSEL
        JSR     PTRCUR
        DEC     COL          ;no backspace: some terminals erase
        JSR     GOCUR
        JSR     ONECHR
        JSR     GOCUR
CLEFT8  LDA     #$01
        STA     SELDON
        STA     NOGO
CLEFT9  RTS
;
CRIGHT  LDA     COL
        STA     TMP1
        JSR     PREMOV
        JSR     FWD
        BCS     CLEFT9
        CMP     #$0D
        BEQ     CLEFT9
        LDX     MARKON
        BEQ     CLEFT9
        LDA     TMP1
        CMP     #MAXCOL-1
        BCS     CLEFT9
        SEC
        SBC     LEFTC
        CMP     #WIDTH-1
        BCS     CLEFT9       ;window moves
        JSR     SETSEL
        JSR     PTRCUR
        JSR     PTRBCK
        JSR     ONECHR
        JMP     CLEFT8
;
;  ONECHR  print the character at PTR as it is in the selection
ONECHR  JSR     INSEL
        JSR     SETREV
        JSR     GETP
        CMP     #$20
        BCC     ONEC1
        CMP     #$7F
        BCC     ONEC2
ONEC1   LDA     #'.'
ONEC2   JSR     KPUT
        LDA     #$00
        JMP     SETREV
;
CHOME   JSR     PREMOV
CHOME1  JSR     BACK
        BCS     CHOME2
        CMP     #$0D
        BNE     CHOME1
        JMP     FWD
CHOME2  RTS
;
CEND    JSR     PREMOV
CEND1   JSR     ATEOL
        BCS     CHOME2
        JSR     FWD
        JMP     CEND1
;
CTOP    JSR     PREMOV
        JMP     TOTOP
CBOT    JSR     PREMOV
        JMP     TOBOT
;
CUP     JSR     PREMOV
        INC     KEEPG
;
;  UP1     one line up. C=1 if this is the first line
UP1     JSR     CALCOL
        BCS     UP1D
UP1A    JSR     BACK
        CMP     #$0D
        BNE     UP1A
        JSR     CALCOL       ;PTR = begin of the line above
        CLC
        LDA     PTR
        ADC     GOAL
        TAY
        LDA     PTR+1
        ADC     #$00
        TAX
        TYA                  ;line shorter than GOAL?
        CMP     GAPLO
        TXA
        SBC     GAPLO+1
        BCS     UP1C
        TYA
        JSR     MOVBCK
UP1C    CLC
UP1D    RTS
;
CDOWN   JSR     PREMOV
        INC     KEEPG
;
;  DN1     one line down. C=1 if this is the last line
DN1     LDA     GAPHI
        STA     PTR
        LDA     GAPHI+1
        STA     PTR+1
DN1A    JSR     GETP1        ;is there a CR?
        BCS     DN1E
        CMP     #$0D
        BNE     DN1A
DN1B    JSR     FWD
        CMP     #$0D
        BNE     DN1B
        LDX     #$00
DN1C    CPX     GOAL
        BCS     DN1D
        JSR     ATEOL
        BCS     DN1D
        JSR     FWD
        INX
        BNE     DN1C
DN1D    CLC
DN1E    RTS
;
CPGUP   LDA     #$00
        BEQ     PAGE
CPGDN   LDA     #$01
PAGE    STA     PGDIR
        JSR     PREMOV
        INC     KEEPG
        LDA     ROW          ;the cursor stays on this row
        STA     PGROW
        LDA     #TXROWS-1
        STA     PGCNT
PAGE1   LDA     PGDIR
        BNE     PAGE2
        JSR     UP1
        JMP     PAGE3
PAGE2   JSR     DN1
PAGE3   BCS     PAGE4
        DEC     PGCNT
        BNE     PAGE1
PAGE4   LDA     PGCNT
        CMP     #TXROWS-1
        BEQ     PAGE5        ;did not move
        LDA     PGROW
        JSR     SETROW
        LDA     #$01
        STA     FULL
PAGE5   RTS
;
CDRAW   JSR     SCRINI
        LDA     #$01
        STA     FULL
        RTS
;
;  CLINE   go to a line, 1 is the first. Only Return: CDRAW
CLINE   JSR     DROPSL
        LDA     #MLINE&$FF
        LDX     #MLINE/256
        JSR     ASK
        BCS     PAGE5
        LDX     INLEN
        BEQ     CDRAW
        CPX     #$05         ;at most 4 digits
        BCS     CLIN9
        LDX     #$00
        STX     CNT
        STX     CNT+1
CLIN1   LDA     INBUF,X      ;CNT = number, BCD
        SEC
        SBC     #'0'
        CMP     #10
        BCS     CLIN9
        LDY     #$04
CLIN2   ASL     CNT
        ROL     CNT+1
        DEY
        BNE     CLIN2
        ORA     CNT
        STA     CNT
        INX
        CPX     INLEN
        BNE     CLIN1
CLIN0   LDA     GAPLO        ;to line CNT
        STA     SAVPOS
        LDA     GAPLO+1
        STA     SAVPOS+1
        JSR     TOTOP
        JSR     CLIND        ;line 0 is also the first
        BCC     CLIN8
CLIN3   JSR     CLIND
        BCC     CLIN8
CLIN4   JSR     FWD          ;to the next line
        BCS     CLIN7
        CMP     #$0D
        BNE     CLIN4
        BEQ     CLIN3
CLIN7   JSR     TOPOS        ;no such line, back
CLIN9   JMP     CNEXT9
;
;  CLIND   CNT = CNT - 1, BCD. C=0 if it was 0
CLIND   SED
        SEC
        LDA     CNT
        SBC     #$01
        STA     CNT
        LDA     CNT+1
        SBC     #$00
        STA     CNT+1
        CLD
CLIN8   RTS
;
CQUIT   LDA     #$01
        STA     QUITF
        RTS
;
; --------------------------------------------------------------
;  Commands that change the text
; --------------------------------------------------------------
INSCH   JSR     DROPSL
        LDA     COL
        CMP     #MAXCOL
        BCS     INSCH8
        LDA     OVERF        ;overwrite: remove the next character
        BEQ     INSCH1
        JSR     ATEOL
        BCS     INSCH1       ;not at the end of the line
        INC     GAPHI
        BNE     INSCH1
        INC     GAPHI+1
INSCH1  LDA     KEY
        JSR     PUTTXT
        BCS     INSFUL
        SEC
        LDA     COL
        SBC     LEFTC
        INC     COL
        CMP     #WIDTH-1
        BCS     INSCH9       ;the window moves
        LDA     KEY
        JSR     KPUT
        LDA     OVERF
        BNE     INSCH7
        JSR     ATEOL
        BCS     INSCH7       ;at the end of the line
;
;  RESTLN  print the text behind the cursor again
RESTLN  LDA     COL
        CMP     #MAXCOL
        BCC     RESTL1
        JMP     JOIN2        ;column not known: the whole line
RESTL1  JSR     SETSEL
        JSR     PTRCUR
        LDX     COL
        JSR     DRWRST
        BCS     INSCH7
        JSR     GOCUR        ;back to the cursor
INSCH7  LDA     #$01
        STA     NOGO
INSCH9  RTS
INSCH8  JMP     BEEP
INSFUL  LDA     #MFULL&$FF
        LDX     #MFULL/256
ERRMSG  JSR     MSGOUT
        JMP     BEEP
;
;  COVER   insert or overwrite. A LF after a CR is ignored, that
;          comes from pasted text
COVER   LDA     KEY
        CMP     #$0A
        BNE     COVER1
        LDA     LASTK
        CMP     #$0D
        BEQ     COVER2
COVER1  LDA     OVERF
        EOR     #$01
        STA     OVERF
        JMP     STATUS
COVER2  RTS
;
CTAB    LDA     OVERF        ;always insert
        PHA
        LDA     #$00
        STA     OVERF
        JSR     CTAB0
        PLA
        STA     OVERF
        RTS
CTAB0   LDA     #' '
        STA     KEY
CTAB1   LDA     COL
        CMP     #MAXCOL
        BCS     INSCH9
        JSR     INSCH
        LDA     MSGF         ;full?
        CMP     #$01
        BEQ     INSCH9
        LDA     COL
        AND     #$07
        BNE     CTAB1
        RTS
;
CENTER  JSR     DROPSL
        LDA     #$0D
        JSR     PUTTXT
        BCS     INSFUL
        JSR     ESCK
        LDA     LEFTC
        BNE     CENT2        ;the window moves
        LDA     ROW
        CMP     #TXROWS
        BCS     CENT2        ;UPDATE scrolls
        CMP     #TXROWS-1
        BCS     CENT1        ;last row
#IF INSLIN == 0
        LDA     #$01         ;print from the cursor row
        STA     BELOW
        BNE     CENT2        ;always
#ENDIF
#IF INSLIN == 1
        LDX     #$00         ;move the rows below one down
        JSR     GOTO
        LDA     #SINSL&$FF
        LDX     #SINSL/256
        JSR     PRSTR
#ENDIF
#IF INSLIN == 2
        JSR     REGION       ;move the rows below one down
        LDA     ROW
        LDX     #$00
        JSR     GOTO
        LDA     #'M'
        JSR     ESCCH
        JSR     NOREG
#ENDIF
CENT1   LDA     #$01
        STA     LINEF
CENT2   LDA     #$00
        STA     NOGO
        RTS
;
CBS     LDA     MARKON
        BNE     DELSEL
        JSR     DELLO
        BCS     CBS9
        CMP     #$0D
        BEQ     JOIN
        LDA     COL
        CMP     #MAXCOL
        BCC     CBS1
        JMP     JOIN2        ;print the whole line
CBS1    LDA     LEFTC
        CMP     COL
        BCS     CBS8         ;the window moves
        DEC     COL
        LDA     #$08
        JSR     KPUT
        JMP     RESTLN
CBS9    JMP     BEEP
CBS8    RTS
;
CDEL    LDA     MARKON
        BNE     DELSEL
        JSR     ATEND
        BCS     CBS9
        LDY     #$00
        LDA     (GAPHI),Y
        INC     GAPHI
        BNE     CDEL1
        INC     GAPHI+1
CDEL1   CMP     #$0D
        BEQ     JOIN
        JMP     RESTLN
;
;  JOIN    two lines became one: move the rows below one up
JOIN    LDA     ROW+1
        BMI     JOIN3        ;above the screen
        LDX     ROW
        INX
        CPX     #TXROWS
        BCS     JOIN2        ;no rows below
        CPX     #TXROWS-1
        BCS     JOIN1
        TXA
        JSR     REGION
        LDA     #TXROWS-1
        LDX     #$00
        JSR     GOTO
        LDA     #$0A
        JSR     KPUT
        JSR     NOREG
JOIN1   LDA     #TXROWS-1
        TAX
        JSR     DRWROW
JOIN2   LDA     #$01
        STA     LINEF
        RTS
JOIN3   LDA     #$01
        STA     FULL
        RTS
;
;  DELSEL  delete the selection
DELSEL  JSR     SETSEL
        LDA     #$00
        STA     MARKON
        LDA     SELHI        ;cursor to the end of it
        STA     SAVPOS
        LDA     SELHI+1
        STA     SAVPOS+1
        JSR     TOPOS
DELS1   LDA     GAPLO
        CMP     SELLO
        BNE     DELS2
        LDA     GAPLO+1
        CMP     SELLO+1
        BEQ     DELS3
DELS2   JSR     DELLO
        JMP     DELS1
DELS3   LDA     #$01
        STA     BELOW
        RTS
;
CMARK   LDA     MARKON
        BNE     CMARK1
        STA     SHSEL
        JSR     SETMRK
        LDA     #MMARK&$FF
        LDX     #MMARK/256
        JMP     MSGOUT
CMARK1  JMP     DROPSL
;
;  CCOPY   copy the selection to the cut and paste area
;  CCUT    and delete it
CCOPY   JSR     COPY
        BCS     CCOP1
        JSR     DROPSL
        LDA     #MCOPY&$FF
        LDX     #MCOPY/256
        JMP     MSGOUT
CCUT    JSR     COPY
        BCC     DELSEL
CCOP1   RTS
;
;  COPY    C=1 and a message if it is not possible
COPY    LDA     #MNOSEL&$FF
        LDX     #MNOSEL/256
        LDY     MARKON
        BEQ     COPY9
        JSR     SETSEL
        SEC                  ;length
        LDA     SELHI
        SBC     SELLO
        STA     CNT
        LDA     SELHI+1
        SBC     SELLO+1
        STA     CNT+1
        SEC                  ;room
        LDA     CLPE
        SBC     CLPB
        STA     TMP
        LDA     CLPE+1
        SBC     CLPB+1
        STA     TMP+1
        LDA     TMP
        CMP     CNT
        LDA     TMP+1
        SBC     CNT+1
        BCS     COPY1
        LDA     #MLARGE&$FF
        LDX     #MLARGE/256
COPY9   JSR     ERRMSG
        SEC
        RTS
COPY1   LDA     CNT
        STA     CLPLEN
        LDA     CNT+1
        STA     CLPLEN+1
        LDA     CLPB
        STA     DST
        LDA     CLPB+1
        STA     DST+1
        JSR     PTRSEL       ;PTR = begin of the selection
COPY2   LDA     LPTR
        CMP     SELHI
        BNE     COPY3
        LDA     LPTR+1
        CMP     SELHI+1
        BEQ     COPY4
COPY3   JSR     GETP
        BCS     COPY4
        STA     (DST),Y
        INC     DST
        BNE     COPY2
        INC     DST+1
        BNE     COPY2
COPY4   CLC
        RTS
;
;  PTRSEL  PTR, LPTR = SELLO
PTRSEL  LDA     SELLO
        STA     PTR
        STA     LPTR
        LDA     SELLO+1
        STA     PTR+1
        STA     LPTR+1
        LDA     SELLO        ;behind the cursor: add the gap
        CMP     GAPLO
        LDA     SELLO+1
        SBC     GAPLO+1
        BCC     PTRS1
        CLC
        LDA     PTR
        ADC     GAPHI
        TAX
        LDA     PTR+1
        ADC     GAPHI+1
        TAY
        SEC
        TXA
        SBC     GAPLO
        STA     PTR
        TYA
        SBC     GAPLO+1
        STA     PTR+1
PTRS1   RTS
;
;  CPASTE  insert the cut and paste area at the cursor
CPASTE  JSR     DROPSL
        LDA     CLPLEN
        STA     CNT
        ORA     CLPLEN+1
        BEQ     CPAS5        ;empty
        LDA     CLPLEN+1
        STA     CNT+1
        JSR     ROOM
        BCS     CPAS6
        LDA     CLPB
        STA     DST
        LDA     CLPB+1
        STA     DST+1
        LDA     ROW          ;first changed row
        STA     PGROW
CPAS1   LDY     #$00
        LDA     (DST),Y
        JSR     PUTTXT
        INC     DST
        BNE     CPAS2
        INC     DST+1
CPAS2   LDA     CNT
        BNE     CPAS3
        DEC     CNT+1
CPAS3   DEC     CNT
        LDA     CNT
        ORA     CNT+1
        BNE     CPAS1
        LDA     ROW+1        ;still on the screen?
        BNE     CPAS4
        LDA     ROW
        CMP     #TXROWS
        BCS     CPAS4
        LDA     PGROW        ;print from the first changed row
        LDX     #TXROWS-1
        JMP     DRWROW
CPAS4   LDA     #$01
        STA     FULL
        RTS
CPAS5   JMP     BEEP
CPAS6   JMP     INSFUL
;
;  ROOM    C=1 if there is no room for CNT characters and the $00
ROOM    SEC
        LDA     GAPHI
        SBC     GAPLO
        STA     TMP
        LDA     GAPHI+1
        SBC     GAPLO+1
        STA     TMP+1
        LDA     CNT
        CMP     TMP
        LDA     CNT+1
        SBC     TMP+1
        RTS
;
CNEW    LDA     #MNEW&$FF
        LDX     #MNEW/256
        JSR     MSGOUT
        JSR     GETKEY
        LDX     #$02
        STX     MSGF
        AND     #$DF
        CMP     #'Y'
        BNE     CNEW1
        JMP     CLRED
CNEW1   RTS
;
; --------------------------------------------------------------
;  Find and replace
; --------------------------------------------------------------
CFIND   JSR     DROPSL
        JSR     ASKFND
        BCS     CNEW1
        LDX     #$00         ;something new: from the cursor
        LDA     INLEN
        BNE     CNEXT1
CNEXT   JSR     DROPSL       ;the same as before:
        LDX     #$01         ;from the next character
CNEXT1  LDA     FNDLEN
        BEQ     CNEXT9
        LDA     GAPLO
        STA     SAVPOS
        LDA     GAPLO+1
        STA     SAVPOS+1
        JSR     SEARCH
        BCC     CNEW1
        JSR     TOTOP        ;not found: again from the begin
        LDX     #$00
        JSR     SEARCH
        BCC     CNEW1
        JSR     TOPOS        ;not found, back
CNEXT9  LDA     #MNOFND&$FF
        LDX     #MNOFND/256
        JMP     ERRMSG
;
;  ASKFND  ask what to find. Return only: the same as before
ASKFND  LDA     #MFIND&$FF
        LDX     #MFIND/256
        JSR     ASK
        BCS     ASKF2
        LDX     INLEN
        BEQ     ASKF2        ;C=0
        STX     FNDLEN
ASKF1   LDA     INBUF-1,X
        STA     FNDBUF-1,X
        DEX
        BNE     ASKF1
        CLC
ASKF2   RTS
;
;  SEARCH  search from X characters after the cursor to the end of
;          the text. C=0: found, the cursor is there
SEARCH  TXA
        CLC
        ADC     GAPHI
        STA     PTR
        LDA     #$00
        ADC     GAPHI+1
        STA     PTR+1
        SEC                  ;last possible place
        LDA     TXTE
        SBC     FNDLEN
        STA     TMP
        LDA     TXTE+1
        SBC     #$00
        STA     TMP+1
SEAR1   LDA     TMP
        CMP     PTR
        LDA     TMP+1
        SBC     PTR+1
        BCC     SEAR5        ;not found
        LDY     #$00
SEAR2   LDA     (PTR),Y
        CMP     FNDBUF,Y
        BNE     SEAR3
        INY
        CPY     FNDLEN
        BNE     SEAR2
        LDA     PTR          ;found, move the cursor
        LDX     PTR+1
        JSR     MOVFWD
        CLC
        RTS
SEAR3   JSR     INCPTR
        JMP     SEAR1
SEAR5   SEC
        RTS
;
;  CREPL   replace from the cursor to the end of the text
CREPL   JSR     DROPSL
        JSR     ASKFND
        BCS     ASKF2
        LDA     FNDLEN
        BNE     CREP0
        JMP     CNEXT9
CREP0   LDA     #MREPL&$FF
        LDX     #MREPL/256
        JSR     ASK
        BCS     ASKF2
        LDA     #$00
        STA     RALL
CREP1   LDX     #$00
CREP2   JSR     SEARCH
        BCS     CREP9        ;no more
        LDA     RALL
        BNE     CREP4
        STA     MSGF         ;A = 0
        JSR     UPDATE       ;show it
        LDA     #MASK&$FF
        LDX     #MASK/256
        JSR     MSGOUT
        JSR     GOCUR
        JSR     GETKEY
        AND     #$DF
        CMP     #'N'
        BNE     CREP3
        LDX     #$01
        BNE     CREP2
CREP3   CMP     #'Y'
        BEQ     CREP4
        CMP     #'A'
        BNE     CREP9
        STA     RALL
CREP4   LDA     INLEN        ;room?
        STA     CNT
        LDA     #$00
        STA     CNT+1
        JSR     ROOM
        BCS     CREP8
        LDA     FNDLEN       ;remove the old text
        CLC
        ADC     GAPHI
        STA     GAPHI
        BCC     CREP5
        INC     GAPHI+1
CREP5   LDX     #$00         ;insert the new text
CREP6   CPX     INLEN
        BEQ     CREP7
        LDA     INBUF,X
        JSR     PUTTXT
        INX
        BNE     CREP6
CREP7   LDA     #$01
        LDX     RALL
        BEQ     CREP7A
        STA     FULL
        BNE     CREP1
CREP7A  LDA     ROW          ;print this line
        TAX
        JSR     DRWROW
        JMP     CREP1
CREP8   JMP     INSFUL
CREP9   LDA     #MDONE&$FF
        LDX     #MDONE/256
        JMP     MSGOUT
;
; --------------------------------------------------------------
;  ASK     print question A, X and read the answer in INBUF, INLEN.
;          C=1 if ^C was typed
; --------------------------------------------------------------
ASK     JSR     MSGOUT
        LDA     #$00
        STA     INLEN
        JSR     ASKPOS
ASK1    JSR     GETKEY
        LDX     #$02
        STX     MSGF
        LDX     INLEN
        CMP     #$0D
        BEQ     ASK8         ;ready
        CMP     #$03
        BEQ     ASK9         ;C=1
        CMP     #$08
        BEQ     ASK3
        CMP     #$7F
        BEQ     ASK3
        BCS     ASK1         ;cursor keys
        CMP     #$20
        BCC     ASK1
        CPX     #INMAX
        BCS     ASK2
        STA     INBUF,X
        INC     INLEN
        JSR     KPUT
        JMP     ASK1
ASK2    JSR     BEEP
        JMP     ASK1
ASK3    TXA                  ;backspace
        BEQ     ASK2
        DEC     INLEN
        LDA     #SBSP&$FF
        LDX     #SBSP/256
        JSR     PRSTR
        JMP     ASK1
ASK8    CLC
ASK9    RTS
;
;  ASKPOS  the answer starts in column 45
ASKPOS  LDA     #TXROWS
        LDX     #44
        JMP     GOTO
;
; --------------------------------------------------------------
;  Save: store the text in the text area. Load from memory
; --------------------------------------------------------------
CSAVE   JSR     DROPSL
        LDA     GAPLO        ;remember the cursor
        STA     SAVPOS
        LDA     GAPLO+1
        STA     SAVPOS+1
        JSR     TOBOT        ;close the gap: the text is in one piece
        LDY     #$00
        TYA
        STA     (GAPLO),Y
        LDA     GAPLO
        STA     SAVEND
        LDA     GAPLO+1
        STA     SAVEND+1
        SEC                  ;room for the part behind the cursor
        LDA     TXTE         ;without damaging the stored text?
        SBC     GAPLO
        STA     CNT
        LDA     TXTE+1
        SBC     GAPLO+1
        STA     CNT+1
        SEC
        LDA     GAPLO
        SBC     SAVPOS
        STA     TMP
        LDA     GAPLO+1
        SBC     SAVPOS+1
        STA     TMP+1
        LDA     TMP
        CMP     CNT
        LDA     TMP+1
        SBC     CNT+1
        BCS     CSAV1        ;no, the cursor stays at the end
        JSR     TOPOS        ;back, this does not erase it
CSAV1   LDA     #MSAVED&$FF
        LDX     #MSAVED/256
        JMP     MSGOUT
CSAV8   LDA     #MBADAD&$FF
        LDX     #MBADAD/256
        JMP     ERRMSG
CSAV9   RTS
;
;  CHKADR  C=1 if SAVADR up to SAVEND is in page 0 or 1, or is used
;          by the editor
CHKADR  LDA     SAVADR+1
        CMP     #$02
        BCC     CHKA9
        LDX     #$08         ;editor, text, cut and paste
CHKA1   LDA     SAVEND       ;ends before it?
        CMP     CHKTAB,X
        LDA     SAVEND+1
        SBC     CHKTAB+1,X
        BCC     CHKA2
        LDA     SAVADR       ;begins after it?
        CMP     CHKTAB+2,X
        LDA     SAVADR+1
        SBC     CHKTAB+3,X
        BCC     CHKA9
CHKA2   TXA
        SEC
        SBC     #$04
        TAX
        BPL     CHKA1
        LDA     SAVADR
        STA     DST
        LDA     SAVADR+1
        STA     DST+1
        CLC
        RTS
CHKA9   SEC
        RTS
;
CLOAD   JSR     DROPSL
        LDA     #MLOAD&$FF
        LDX     #MLOAD/256
        JSR     ASKADR
        BCS     CSAV9
        LDA     SAVADR       ;search the $00
        STA     PTR
        LDA     SAVADR+1
        STA     PTR+1
        SEC                  ;largest length
        LDA     TXTE
        SBC     TXTB
        STA     CNT
        LDA     TXTE+1
        SBC     TXTB+1
        STA     CNT+1
CLOA1   LDY     #$00
        LDA     (PTR),Y
        BEQ     CLOA3
        JSR     INCPTR
        LDA     CNT
        BNE     CLOA2
        DEC     CNT+1
CLOA2   DEC     CNT
        LDA     CNT
        ORA     CNT+1
        BNE     CLOA1
        LDA     #MNOTXT&$FF  ;no $00, or too large
        LDX     #MNOTXT/256
        JMP     ERRMSG
CLOA3   LDA     PTR
        STA     SAVEND
        LDA     PTR+1
        STA     SAVEND+1
        JSR     CHKADR
        BCC     CLOA7
        JMP     CSAV8
CLOA7   JSR     CLRED
CLOA4   LDY     #$00
        LDA     (DST),Y
        BEQ     CLOA6
        CMP     #$0A         ;no line feeds
        BEQ     CLOA5
        JSR     PUTTXT
CLOA5   INC     DST
        BNE     CLOA4
        INC     DST+1
        BNE     CLOA4
CLOA6   JSR     TOTOP
        LDA     #MLOADD&$FF
        LDX     #MLOADD/256
        JMP     MSGOUT
;
;  ASKADR  print question A, X and read a hex address in SAVADR.
;          Return only: the same as before. C=1: stop
ASKADR  JSR     ASK
        BCS     ASKA9
        LDX     #$00
        LDA     INLEN
        BEQ     ASKA8        ;the same address
        STX     DST
        STX     DST+1
ASKA1   LDA     INBUF,X
        CMP     #'$'         ;$ is allowed
        BEQ     ASKA4
        CMP     #'a'
        BCC     ASKA2
        AND     #$DF
ASKA2   SEC
        SBC     #'0'
        CMP     #10
        BCC     ASKA3
        SBC     #7
        CMP     #10
        BCC     ASKA7
        CMP     #16
        BCS     ASKA7
ASKA3   LDY     #$04
ASKA5   ASL     DST
        ROL     DST+1
        DEY
        BNE     ASKA5
        ORA     DST
        STA     DST
ASKA4   INX
        CPX     INLEN
        BNE     ASKA1
        LDA     DST
        STA     SAVADR
        LDA     DST+1
        STA     SAVADR+1
ASKA8   LDA     SAVADR+1     ;none given yet
        BEQ     ASKA7
        CLC
        RTS
ASKA7   LDA     #MBADAD&$FF
        LDX     #MBADAD/256
        JSR     ERRMSG
        SEC
ASKA9   RTS
;
; --------------------------------------------------------------
;  Strings
; --------------------------------------------------------------
SINIT   .BYTE   $1B,'[','m',$1B,'[','2','J',$00
SEXIT   .BYTE   $1B,'[','r',$1B,'[','2','4',$3B,'1','H',$0D,$0A,$00
SREG    .BYTE   $3B,'2','3','r',$00
SINSL   .BYTE   $1B,'[','1','L',$00
SBSP    .BYTE   $08,' ',$08,$00
MHELP   .TEXT   "^W Save ^O Load ^F Find ^R Repl ^B Mark ^C Copy "
        .TEXT   "^K Cut ^V Paste ^Q Quit "
MHELPM  .TEXT   "INS"
        .BYTE   $00
MINSOV  .TEXT   "INSOVR"
MFULL   .TEXT   "Memory full"
        .BYTE   $00
MMARK   .TEXT   "Mark set, select with the cursor keys"
        .BYTE   $00
MCOPY   .TEXT   "Copied"
        .BYTE   $00
MNOSEL  .TEXT   "Nothing selected, use ^B"
        .BYTE   $00
MLARGE  .TEXT   "Selection too large"
        .BYTE   $00
MNEW    .TEXT   "Delete the text? Y/N"
        .BYTE   $00
MNOFND  .TEXT   "Not found"
        .BYTE   $00
MFIND   .TEXT   "Find (Return = same as before):"
        .BYTE   $00
MLINE   .TEXT   "Go to line (Return = draw the screen):"
        .BYTE   $00
MREPL   .TEXT   "Replace by:"
        .BYTE   $00
MASK    .TEXT   "Replace? Y = yes  N = no  A = all  Q = stop"
        .BYTE   $00
MDONE   .TEXT   "Ready"
        .BYTE   $00
MLOAD   .TEXT   "Load from address (Return = "
        .BYTE   $03
        .TEXT   "):"
        .BYTE   $00
MSAVED  .TEXT   "Saved "
        .BYTE   $01,'-',$04,$00
MLOADD  .TEXT   "Loaded "
        .BYTE   $03,'-',$04,$00
MBADAD  .TEXT   "This address is not possible"
        .BYTE   $00
MNOTXT  .TEXT   "No text there, or too large"
        .BYTE   $00
;
; --------------------------------------------------------------
;  Variables
; --------------------------------------------------------------
EDGO    .WORD   $0000        ;line to start at
SAVADR  .WORD   $0000        ;last address of load
;
VARS                         ;cleared at the start
ROW     .BLOCK  2            ;screen row of the cursor, signed
MROW    .BLOCK  2            ;row of the mark    (in this order,
OLDROW  .BLOCK  2            ;row before the key  see SETROW)
COL     .BLOCK  1            ;column of the cursor in the line
LEFTC   .BLOCK  1            ;first column on the screen
GOAL    .BLOCK  1            ;column for up and down
KEEPG   .BLOCK  1            ;<>0: keep GOAL
FULL    .BLOCK  1            ;see UPDATE
BELOW   .BLOCK  1
LINEF   .BLOCK  1
NOGO    .BLOCK  1
SELDON  .BLOCK  1
MARKON  .BLOCK  1            ;<>0: there is a selection
SHSEL   .BLOCK  1            ;<>0: made with Shift
MARK    .BLOCK  2            ;the other end of it, as LPTR
MSGF    .BLOCK  1            ;1 message on the last row, 2 remove it
QUITF   .BLOCK  1
REVON   .BLOCK  1            ;<>0: screen is in reverse video
KEY     .BLOCK  1            ;the key
LASTK   .BLOCK  1            ;the key before it
OVERF   .BLOCK  1            ;1: overwrite
SHIFT   .BLOCK  1            ;<>0: with Shift
PAR1    .BLOCK  1            ;numbers in a cursor key
PAR2    .BLOCK  1
DRAWN   .BLOCK  1
DROW    .BLOCK  1
DLAST   .BLOCK  1
PGROW   .BLOCK  1
PGCNT   .BLOCK  1
PGDIR   .BLOCK  1
TMP1    .BLOCK  1
RALL    .BLOCK  1            ;<>0: replace all
FNDLEN  .BLOCK  1            ;length of FNDBUF
INLEN   .BLOCK  1            ;length of INBUF
CLPLEN  .BLOCK  2            ;length of the cut text
SAVPOS  .BLOCK  2            ;a position, as LPTR
LIMIT   .BLOCK  2            ;MOVFWD, MOVBCK
SAVEND  .BLOCK  2
VAREND
IOSAV   .BLOCK  1
ZPSAV   .BLOCK  ZPLEN
FNDBUF  .BLOCK  INMAX
INBUF   .BLOCK  INMAX
EDLAST                       ;end of the program + 1
        .END
