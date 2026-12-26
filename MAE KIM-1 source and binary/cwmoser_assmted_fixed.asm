;
; CW Moser MAE ASSM/TED for the KIM-1
;
; Reconstructed source from disassmembly of dumped original binary 1979
; Comments taken from source Junior version
; TApe I/O form Fast Cassette source listing
; Version with fixes, NOT identical to the original binary
;
; Hans Otten, Februari 2024,  TASM32
; Documentation added December 2026
;
; Sources for the comments:
;  - ASSM/TED manual, Eastern House Software, with KIM errata
;  - listing by U.O. Schroder, 1980, how to adapt the I/O of the KIM version
;  - "Dissecting C.W. Moser's ASSM/TED 1.0", F. Turco, COMPUTE! April 1981
;  - the source of the Elektor Junior version
;  - tests of the original binary in a 6502 emulator
;
; Entry points
;   $2000 cold start    $2003 warm start    $4141 load tape    $4152 save tape
;
; Build
;   ptasm -65 -b cwmoser_assmted_fixed.asm assmted_fixed.bin
;
; Fixes, marked with FIX in the source
;   FINDLNGE  >DELETE, >COPY and >MOVE could take a line too many
;   NXTWSK    error 2 at the 32nd macro call with ...LABEL
;   FORMAT1   FORMAT SET 31 set the label width to 0
;   PRTAB     the TAB key stored a space instead of the tab
;   WAITLF    an extra NUL was sent after each new line. Now as in the listing
;             by Schroder, with a slightly shorter delay after the line feed
; The first fix needs 2 bytes. An instruction that was never reached is removed
; at BSCHAR, so only the code from LNNRLESS to BSCHAR moves up 2 bytes. All
; other addresses, also those in the manual, are the same as in the original
;
; Memory
;   $00AC-$00EA  zero page variables
;   $0100-$01DF  variables, line buffer, edit strings at the bottom of the stack page
;   $2000-$4162  program, the Fast Cassette routines start at $4000
;   $4163-$53FF  text file            defaults, change with >SET or at DEFAULTS
;   $5400-$5EFF  label file
;   $5F00-$5FFF  relocatable buffer
;
; Text file, one entry for each line
;   2 bytes  line number, BCD, low byte first
;   n bytes  text, bit 7 is set in the last character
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
; Conventions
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
; Zeropage
;
NULVECTOR 	=  $00			; ^Y jumps here
USRVECTOR 	=  $03			; >USER command jumps here
BASVECTOR 	=  $06			; ^B jumps here (BASIC)
;
DISCI 	 	=  $AC			; input device: 0 = tape, 1 = disk (set by >LOOKUP)
DISCO 	 	=  $AD			; output device: 0 = tape, 1 = disk (set by >ENTER)
DISCCVEC 	=  $AE			; vector: >DC disk command, string at CRT,Y
DISC1 	 	=  $B0			; vector: >ENTER, open/close output file
DISC2 	 	=  $B2			; vector: >LOOKUP, open/close input file
DISCOVEC 	=  $B4			; vector: save TSTART..TEND to disk
DISCIVEC 	=  $B6			; vector: load TSTART..TEND from disk
;
SAVEM 	 	=  $B9			; (2 bytes, $B9-$BA) SPRES before adding a label
ASSMLNKNO 	=  $BA			; not used here, overlaps SAVEM+1 (RAE uses it)
MACSUPPRS 	=  $BB			; <>0: inside a macro definition, skip lines
MACEXPAND 	=  $BC			; macro nesting depth, 0 = not expanding
MACSRCH 	=  $BD			; <>0: EVLABEX must look for a macro name
CALLEXP 	=  $BE			; <>0: macro call seen, .MD line still to come
;
CONDSUP 	=  $BF			; <>0: condition false, skip lines until ***
SYMBOLIC 	=  $C0			; <>0: last operand term was a label
LSTEXPOB 	=  $C1			; <>0: list object code of macros (.ES)
MACSEQ 		=  $C2			; (2) macro sequence number, for ...LABEL
FILESEQ 	=  $C4			; (2) file sequence number, for !!!LABEL
;
SAVEXX 		=  $C6			; not used
SAVEYY 		=  $C7			; not used
;
PURECL 		=  $C8			; address of the 256 byte relocatable buffer, low
PURECH 		=  $C9			; same, high
;
MGFLAG 		=  $CA			; <>0: .MG seen, keep this file in memory
MGADDR 		=  $CB			; (2) where the next source file is loaded
;
DELIM 		=  $CD			; string delimiter in >EDIT and >FIND
SAVE 		=  $CE			; scratch; line length in the line editor
DC 			=  $CF			; scratch; don't care character in >EDIT and >FIND
PNTR 		=  $D0			; index in MNEMMODS of the mnemonic found
PROCADDRS 	=  $D1			; (2) value of the operand expression
TPRES 		=  $D3			; (2) present end of the text file
SPRES 		=  $D5			; (2) present end of the label file
PC 			=  $D7			; (2) program counter (.BA)
REL 		=  $D9			; (2) address where object code is stored (.MC)
ERRORS 		=  $DB			; (2) error count, BCD; also count of >EDIT/>FIND
SCRAT0 		=  $DD			; (2) pointer to the current text line or label
SCRAT1 		=  $DF			; pointer low; hex letter seen (GETCRTHX)
SCRAT2 		=  $E0			; pointer high of SCRAT1; number of digits
SCRAT3 		=  $E1			; pointer low; scratch
SCRAT4 		=  $E2			; pointer high of SCRAT3; scratch
SUPPRESS0	=  $E3			; <>0: suppress output (^O)
SAVEY 		=  $E4			; saves Y during character I/O
SAVEX 		=  $E5			; saves X during character I/O
;
LN2BOUT 	=  $E6			; <>0: source line still has to be listed
LNINDEX 	=  $E7			; column in the listing, 0 = nothing printed yet
LIBYM 		=  $E8			; not used
LINELEN 	=  $E9			; index of last character of the source line
AUTOTAB 	=  $EA			; column of the mnemonic when formatting
;
;
TXST 		=  $100			; (2) text file start     ( >SET ts )
TXEN 		=  $102			; (2) text file end       ( te )
STST 		=  $104			; (2) label file start    ( ls )
STEN 		=  $106			; (2) label file end      ( le )
FIRST 		=  $108			; (2) line number, BCD; first parameter
LAST 		=  $10A			; (2) line number, BCD; second parameter
INCBY 		=  $10C			; (2) increment of >AUTO, BCD
MANU 		=  $10E			; <>0: manuscript mode, no line numbers
FORMAT		=  $10F			; <>0: tabulate output
FILENO 		=  $110			; file number wanted, 0 = any
HEXDEC 		=  $111			; <>0: decimal only; pass 3: next byte is a directive
TERM 		=  $112			; <>0: stop at an error (.CE clears it)
PASS 		=  $113			; 0 = pass 1, 1 = pass 2, $FF = pass 3 (>OUTPUT)
CONTAPE 	=  $114			; <>0: source continues on tape (.CT)
AU 			=  $115			; <>0: auto line numbering active
OSTORE 		=  $116			; <>0: store object code in memory (.OS)
TLIST 		=  $117			; <>0: make a listing (.LS)
ADDRS 		=  $118			; (2) value of one term of an expression
ADDPAD 		=  $11A			; line length; number of undefined labels; scratch
CURSAVE 	=  $11C			; (2) address of the line before the one found
EXT			=  $11E			; <>0: expression has an internal label (relocate)
PRINTCTL 	=  $11F			; <>0: printer on ( >HARD SET )
CRTEX 		=  $18F			; edit strings; actual macro parameters
LINECNTR 	=  $120			; line counter for the printer
PAGENUMB 	=  $121			; page number, BCD
RECPOINT 	=  $122			; index in the relocatable buffer
LOADNO 		=  $123			; 0 = read but do not store, 1 = load
TSTART 		=  $124			; (2) start address for load and save
TEND 		=  $126			; (2) end address + 1 for load and save
HFILENO 	=  $128			; file header on tape: file number, $EE = end mark
HSTART 		=  $129			; (2) file header: start address
HEND 		=  $12B			; (2) file header: end address + 1
DELAY1 		=  $12D			; delay counter
DELAY2 		=  $12E			; delay counter
ASLNSV 		=  $12F			; (2) line number where assembly starts
EDITFINDC 	=  $131			; 0 = >EDIT, <>0 = >FIND
TABSN 		=  $133			; <>0: busy with >EDIT or >FIND
CRT 		=  $135			; line buffer, $135-$18A
;
TOP 		=  $1FE			; bottom of stack: address of the main source line
;
; Zeropage for Fast cassette interface
; Note: these overlap the disk vectors DISC2, DISCOVEC and DISCIVEC.
; Loading or saving a tape destroys those vectors
;
CHECKSUM	= $B2				; (16 bit checksum)
FORMBYTE	= $B4
SYNCCOUNT	= FORMBYTE
BITCOUNT	= $B5
ADDR		= $B6
COUNT		= ADDR
;
; Page 1 for Fast cassete interface
;
; LOADNO	= $0123				; 00 =No load, 01 = load
START		= $0124				; start address
END			= $0126				; End address + 1


; KIM I/O for character I/O, Break test and Fast Cassette interface
;
; Ports:
CPORT		=	$1702			; Data port for I/O motor and ausio cassette
								; bit 0 is motor control save recorder
								; bit 1  is motor control load recorder
								; bit 2 is read from cassette, bit 3 write to
CPORTD		=	$1703			; Data direction register CPORT
SAD			= 	$1740			; TTY in bit, for breaktest
;
; KIM Monitor
GETCH		= 	$1E5A			; read from TTY in A with hardware echo
OUTCH		= 	$1EA0 			; write to TTY
IRQVEC		= 	$17FE			; IRQ/BRK vector
KIMSAVE		= 	$1C00			; BRK entry of the KIM monitor
;
          .org $2000
;
          	JMP 	COLDSTART 	; Jump coldstart
;
          	JMP 	WARMSTRT	; Jump warmstart

; defaults for memory areas
			.WORD	DEFAULTS
			.WORD 	HALAYOUT
          	.WORD	EXIT0000
          	.WORD 	ERR.0
			.WORD	HALAYOUT1
;
; Cold start: reset all switches, set the default memory areas, clear the text file
;
COLDSTART  	LDX 	#$FF		;
          	TXS
          	INX
          	STX 	DISCI				; input from tape
          	STX 	DISCO				; output to tape
          	STX 	PASS
          	STX 	SUPPRESS0
          	STX 	PRINTCTL
          	LDA 	#$17		; not used. $3A in the Junior and 65C02 versions
          	NOP
          	JSR 	SETBNDS
          	NOP							; room for changes, JSR INIT was added
          	NOP
          	NOP
          	NOP
          	NOP
          	JSR 	INIT
          	LDA 	#$01
          	STA 	LINECNTR
          	STA 	PAGENUMB
          	STA 	FORMAT
          	STA 	ERRORS
          	STX 	INCBY
          	STX 	INCBY+1
          	STX 	MANU
          	LDY 	#MESCOLD-MESERROR
          	JSR 	MESSAGE
          	LDA 	#$0B
          	STA 	AUTOTAB				; mnemonic in column 11
;
; >CLEAR: empty the text file and print the memory areas
;
CLEAR     	JSR 	TXTCLEAR
          	STX 	HFILENO
          	JSR 	PRBOUNDS
;
; Command loop. MONL0OFF also stops both tape motors
;
MONL0OFF   	JSR 	TD0OFF
MONL1OFF   	JSR 	TD1OFF
MONLOOP    	LDX 	#$00
;
; Command loop, X must be 0
;
MONLOOP1   	CLD
          	NOP
          	NOP
          	NOP
          	LDA 	#$00
          	NOP
          	NOP
          	NOP
          	STA 	PASS
          	STA 	TABSN
          	JSR 	OUTCR
;
; Read a line. A line that starts with a digit goes to the text file (INTXT),
; other lines are commands. SRCHCOM only returns when the command is unknown
;
LNCOM     	LDX 	#$FF
          	STX 	TERM				; stop at errors
          	STX 	HEXDEC				; parameters are decimal
          	TXS
          	INX
          	STX 	CONTAPE
          	STX 	AU
          	JSR 	INTXT
          	LDY 	#$00
          	JSR 	NXTLETTER
          	CPY 	#$50
          	BCS 	LNCOM
          	JSR 	SRCHCOM
          	LDX 	#$ED				; error in command input
          	JMP 	ERR.0		; ERROR IN COMMAND INPUT
;
; Make the text file empty
;
TXTCLEAR   	LDA 	TXST
          	STA 	TPRES
          	LDA 	TXST+1
          	STA 	TPRES+1
;
; Write the end mark of the text file at TPRES+2.  In: X = 0
;
TXTEND0    	TXA
          	LDY 	#$02
          	STA 	(TPRES),Y
          	RTS
;
; >BREAK and ^C: back to the KIM monitor, G continues at the warm start
;
BREAK     	LDA 	#$80
          	NOP
          	NOP
          	NOP
          	BRK
          	NOP
          	NOP
;
; Warm start: print the memory areas, keep text and labels
;
WARMSTRT	JSR 	PRBOUNDS
          	JMP 	MONLOOP
;
; >AUTO n: set the line number increment, 0 = off
;
AUTO       	LDX 	#INCBY-TXST
          	JSR 	GETDECPARM
          	JMP 	MONLOOP1
;
; >GET Fx y
;
GET1       	JSR 	GET
          	JMP 	MONLOOP
;
; >FORMAT SET n or CLEAR. n = number of characters for a label, max 31
; FIX: 31 gave 0 in the original
;
FORMAT1    	JSR 	GETCRTUP
          	STA 	FORMAT
          	CMP 	#'C'
          	BNE 	FORMSETD
          	STX 	FORMAT
FORMSETD   	JSR 	NXTWORD
          	CPY 	#$50
          	BCS 	MONLOOP11
          	STX 	HEXDEC
          	LDA 	#$01
          	STA 	PASS
          	JSR 	OPERTST
          	INC 	PROCADDRS
          	LDA 	PROCADDRS
          	AND 	#$3F				; FIX: was $1F
          	STA 	AUTOTAB
MONLOOP11  	JMP 	MONLOOP1
;
; >MANUSCRIPT SET or CLEAR: print text without or with line numbers
;
MANUSCR    	JSR 	GETCRTUP
          	STA 	MANU
          	CMP 	#'C'
          	BNE 	MONLOOP12
          	STX 	MANU
MONLOOP12  	JMP 	MONLOOP1
;
; >ASSEMBLE LIST x or NOLIST x: clear the label file, assemble from line x
;
ASSMBLE    	STX 	CONTAPE
          	STX 	PASS
          	TYA
          	PHA
          	JSR 	SPRESSTST
          	JSR 	STEND0
          	STX 	HEXDEC
          	PLA
          	TAY
          	STX 	TLIST
          	JSR 	GETCRTUP
          	CMP 	#'N'
          	BEQ 	ASLC
          	CMP 	#'L'
          	BNE 	ASGFRST
          	INC 	TLIST
ASLC    	JSR 	NXTWORD
ASGFRST    	JSR 	INFL
          	LDA 	FIRST
          	STA 	ASLNSV
          	LDA 	FIRST+1
          	STA 	ASLNSV+1
          	JMP 	ASSEMBLE
;
; >RUN label or address: call the program, it returns with RTS
;
RUN          	LDA 	#$01
          	STX 	HEXDEC
          	STA 	PASS
          	JSR 	OPERTST
          	JSR 	NXTWORD
          	JSR 	EXRUN
          	JMP 	MONLOOP1
;
EXRUN     	JMP 	(PROCADDRS)
;
; >PRINT x y: list lines.  PRINT / lists the last line, by searching for a line
; number that is too high: CURSAVE then points to the last line
;
PRINTP     	LDA 	CRT,Y
          	CMP 	#'/'
          	BNE 	LIFL
          	LDA 	#$FF				; line number $FFxx does not exist
          	STA 	FIRST+1
          	JSR 	FINDLNGE
          	LDA 	CURSAVE
          	STA 	SCRAT0
          	LDA 	CURSAVE+1
          	STA 	SCRAT0+1
          	JSR 	LILINE
          	JMP 	MONLOOP1

LIFL     	JSR 	INFL
          	JSR 	LILAST
          	JMP 	MONLOOP1
;
; Write the relocatable buffer as a file to tape 0 or disk
;
PUTRBUF    	LDA 	PURECL
          	STA 	HSTART
          	CLC
          	ADC 	RECPOINT
          	STA 	HEND
          	LDA 	PURECH
          	STA 	HSTART+1
          	ADC 	#$00
          	STA 	HEND+1
          	STX 	RECPOINT
;
; Write header and data to tape 0 with motor control, or to disk
;
PUTIT     	JSR 	TD0ONW
          	STY 	SAVE
          	JSR 	PUTHF
          	LDY 	SAVE
          	JSR 	TD0OFW
          	RTS
;
; Get file number Fnn from the command line in FILENO, 0 if there is none
;
GETFILNO   	STX 	FILENO
          	JSR 	GETCRTUP
          	CMP 	#'F'
          	BNE 	RETGFLN
          	INY
          	LDX 	#LAST-TXST
          	JSR 	GETDECPARM
          	LDA 	LAST
          	STA 	FILENO
          	JSR 	NXTLETTER
RETGFLN    	RTS
;
; List lines until line LAST or the end of the text.  In: flags of FINDLNGE
;
LILAST     	BEQ 	LILAST3
          	BCC 	LILINE
LILAST1    	LDY 	#$02
LILAST2    	DEY
          	BMI 	LILINE
          	LDA 	LAST,Y
          	CMP 	(SCRAT0),Y
          	BEQ 	LILAST2
          	BCS 	LILINE
LILAST3    	JSR 	LIEND
          	RTS
;
; List the line at SCRAT0, then go on with the next one
;
LILINE     	JSR 	CRTTXTLIN
          	LDA 	MANU
          	BNE 	LINOLNNR
          	JSR 	PRSPFRST
          	JSR 	OUT2SP
LINOLNNR   	JSR 	PRCRT
          	JSR 	OUTCR
          	JSR 	NXTLILA
          	LDY 	#$02
          	LDA 	(SCRAT0),Y
          	BNE 	LILAST1
;
; Print // and a new line
;
LIEND     	JSR 	CLRSPR
          	JSR 	OUTCR
          	RTS
;
; Switch output on again and print //
;
CLRSPR     	STX 	SUPPRESS0
          	LDA 	#'/'
          	JSR 	OUTCHAR
          	LDA 	#'/'
          	JSR 	OUTCHAR
          	RTS
;
; Get parameters x and y in FIRST and LAST and find line FIRST.
; Without y LAST is 0.  Without x and y FIRST is 0, LAST is $FFxx (all lines)
; Out: see FINDLNGE
;
INFL     	LDX 	#FIRST-TXST
          	JSR 	GETDECPARM
          	CPY 	#$50
          	BCC 	INLAST
          	LDA 	#$FF
          	STA 	LAST+1
          	BNE 	FINDLNGE
;
INLAST     	JSR 	NXTLETTER
          	LDX 	#LAST-TXST
          	JSR 	GETDECPARM
;
; Find line FIRST, or the first line with a higher number
; Out: SCRAT0 = address of the line, CURSAVE = address of the line before it
;      Z=1 C=0      end of text reached
;      Z=0 C=0 N=1  line found
;      Z=0 C=1      N=0  higher line found
; FIX: COPY, MOVE and DELETE use BPL to see if the line was found, but N came from
; the CMP and was also 1 when the two BCD bytes were $80 or more apart
;
FINDLNGE    JSR 	SR0TXST
;
; As FINDLNGE, but search from SCRAT0
;
FNDEOF     	LDY 	#$02
          	LDA 	(SCRAT0),Y
          	BNE 	CMPLNNR
FNDLNGE    	CLC
          	RTS
;
CMPLNNR   	DEY
          	BMI  	FNDLNGE
          	LDA 	(SCRAT0),Y
          	CMP 	FIRST,Y
          	BEQ 	CMPLNNR
          	BCC 	LNNRLESS
          	LDA 	#$01				; FIX: N=0, C stays 1
          	RTS
;
; Line number is too low: remember this line in CURSAVE, try the next one
;
LNNRLESS   	LDA 	SCRAT0
          	STA 	CURSAVE
          	LDA 	SCRAT0+1
          	STA 	CURSAVE+1
          	JSR 	NXTLILA
          	JMP 	FNDEOF
;
; Store A in the relocatable buffer.  Keeps Y
;
STINRBUF   	STY 	SAVE
          	LDY 	RECPOINT
          	STA 	(PURECL),Y
          	INC 	RECPOINT
          	LDY 	SAVE
          	RTS
;
; Last part of .SI and .SE: store the operand as an address
;
SEILOW     	LDA 	PASS
          	BPL 	SEINP2
          	LDA 	#$4F				; directive: address follows
          	INC 	HEXDEC
          	JSR 	STPROB
SEINP2     	JMP 	STPRLOPR
;
; A = first character of the entry at SCRAT0.  Z=1 at the end of the file
;
GETFRSTCH     	LDY 	#$02
          	LDA 	(SCRAT0),Y
          	RTS
;
; Start pass 2, for >PASS
;
EXPASS2   	INC 	PASS
          	JMP 	ASAUTOP2
;
; Read a line in CRT. Returns if it is a command.
; If it starts with a digit the line is stored in the text file, replacing a
; line with the same number. A number without text deletes the line.
; With >AUTO on it goes on until // is entered. Ends with JMP LNCOM
;
INTXT     	JSR 	INLINE
          	LDY 	#$00
          	LDA 	CRT,Y
          	CMP 	#'0'
          	BCC 	INNOTXT
          	CMP 	#':'
          	BCC 	INTXTLINE
INNOTXT    	RTS
;
INTXTLINE    LDX 	#FIRST-TXST
          	JSR 	PARM
          	STY 	SCRAT3
          	LDA 	ADDPAD
          	SEC
          	SBC 	SCRAT3
          	STA 	ADDPAD
SRCHENTRY  	JSR 	FILNDEL
          	LDY 	SCRAT3
          	JSR 	NXTLETTER
          	CPY 	#$50
          	BCS 	AU1
          	LDY 	SCRAT3
          	JSR 	INSRTLN
AU1    	 	JSR 	ADJAU
          	BEQ 	LNCOM1
          	LDA 	FIRST
          	CLC
          	SED
          	ADC 	INCBY
          	STA 	FIRST
          	LDA 	FIRST+1
          	ADC 	INCBY+1
          	STA 	FIRST+1
          	CLD
          	JSR 	PRFIRST
          	JSR 	INLINE
          	LDY 	#$00
          	STY 	SCRAT3
          	JSR 	CMP11
          	BNE 	SRCHENTRY
          	JSR 	OUTCR
LNCOM1     	JMP 	LNCOM
;
; Z=1 if the line in CRT is //
;
CMP11     	LDY 	#$00
          	JSR 	NXTLETTER
          	LDA 	CRT,Y
          	CMP 	#'/'
          	BNE 	RET3
          	CMP 	CRT+1,Y
RET3     	RTS
;
; Get a decimal parameter, error 9 if it contains a hex letter
; In: X = destination - TXST, Y = index in CRT
;
PARMDCML   	JSR 	PARM
          	CPY 	#$50
          	BCS 	RET4
          	LDA 	SCRAT1
          	BEQ 	RET4
ILLCHINDEC  LDX 	#$00
          	JMP 	ERR.9
;
RET4     	RTS
;
; As PARMDCML, the number must be followed by a space
;
GETDECPARM  JSR 	PARMDCML
          	LDA 	#$20
          	CMP 	CRT,Y
          	BNE 	ILLCHINDEC
          	RTS
;
; AU = 0 (and Z=1) if the auto line number increment is 0
;
ADJAU      	CLC
          	LDA 	INCBY				; auto line numbering on?
          	ADC 	INCBY+1
          	STA 	AU
          	RTS
;
; Insert the line in CRT at SCRAT0
; In: Y = index of the text in CRT, ADDPAD = length + 1, FIRST = line number
; Error F if the text file is full
;
INSRTLN    	TYA
          	PHA
          	JSR 	SR12TPRES
          	LDA  	ADDPAD
          	SEC
          	ADC 	TPRES
          	PHA
          	TXA
          	ADC 	TPRES+1
          	CMP 	TXEN+1
          	BCC 	NEWTPRES
          	BEQ 	TXTOVFLW1
TXTOVFLW  	JMP 	ERR.F
;
TXTOVFLW1  	TAY
          	PLA
          	CMP 	TXEN
          	BCS 	TXTOVFLW
          	PHA
          	TYA
NEWTPRES   	STA 	TPRES+1
          	PLA
          	STA 	TPRES
          	JSR 	SR34TPRES
          	JMP 	MOVEDUP
;
; Move the text from SCRAT0 to the end up, last byte first
;
MOVEUP    	JSR 	DECSCR12
          	JSR 	DECSCR34
          	LDA 	(SCRAT1,X)
          	STA 	(SCRAT3,X)
MOVEDUP    	LDA 	SCRAT0
          	CMP 	SCRAT1
          	BNE 	MOVEUP
          	LDA 	SCRAT0+1
          	CMP 	SCRAT2
          	BNE 	MOVEUP
          	LDY 	#$00
          	LDA 	FIRST
          	STA 	(SCRAT0),Y
          	LDA 	FIRST+1
          	INY
          	STA 	(SCRAT0),Y
          	PLA
          	TAX
ADDLINE    	INY
          	LDA 	CRT,X
          	INX
          	STA 	(SCRAT0),Y
          	CPY  	ADDPAD
          	BNE 	ADDLINE
          	ORA 	#$80				; bit 7 marks the last character
          	STA 	(SCRAT0),Y
          	LDX 	#$00
          	JSR 	TXTEND0
          	RTS
;
; Delete line FIRST if it is there
; Out: SCRAT0 = place where line FIRST can be inserted
;
FILNDEL    	JSR 	FINDLNGE
          	BNE 	DELIFEQ
RETF     	RTS
;
DELIFEQ    	BCS 	RETF
          	JSR 	SR12SR0
          	JSR 	NXTLILA
;
; Delete text: move everything from SCRAT0 to the end down to SCRAT1
;
MOVEDOWN   	LDY 	#$02
          	LDA 	(SCRAT0),Y
          	BNE 	MVDLNNR
          	LDA 	SCRAT1
          	STA 	TPRES
          	LDA 	SCRAT2
          	STA 	TPRES+1
          	JSR 	TXTEND0
          	JSR 	FINDLNGE
          	RTS
;
MVDLNNR    	LDA 	(SCRAT0,X)
          	STA 	(SCRAT1,X)
          	JSR 	INCSCR0
          	JSR 	INCSCR12
          	DEY
          	BNE 	MVDLNNR
MVDLINE1   	LDA 	(SCRAT0,X)
          	STA 	(SCRAT1,X)
          	PHP
          	JSR 	INCSCR0
          	JSR 	INCSCR12
          	PLP
          	BPL 	MVDLINE1
          	BMI 	MOVEDOWN
;
; SCRAT0 = next line in the text file or next label in the label file
;
NXTLILA    	JSR 	INCSCR0
MVDLINE   	JSR 	INCSCR0
          	LDA 	(SCRAT0,X)
          	BPL 	MVDLINE
          	JSR 	INCSCR0
          	RTS
;
; Copy the line at SCRAT0 to CRT, in columns if FORMAT is set
; Out: FIRST = line number, Y = index of the last character, X = 0
;
CRTTXTLIN  	JSR 	CLRCRTBUF
          	LDA 	(SCRAT0),Y
          	STA 	FIRST
          	INY
          	LDA 	(SCRAT0),Y
          	STA 	FIRST+1
          	INY
          	LDA 	FORMAT
          	BEQ 	UNTILEOL
          	LDA 	(SCRAT0),Y
          	CMP 	#$3B
          	BEQ 	UNTILEOL
          	CMP 	#$20
          	BEQ 	MNEMFIELD
          	JSR 	ONEWORD
MNEMFIELD  	JSR 	TONXTWRD
          	LDX 	AUTOTAB
          	CMP 	#$3B			; ';'
          	BEQ 	UNTILEOL
          	JSR 	ONEWORD
          	JSR 	TONXTWRD
          	CMP 	#$3B			; ';'
          	BEQ 	COMMFIELD
          	JSR 	ONEWORD
          	JSR 	TONXTWRD
          	CMP 	#$3B
          	BNE 	UNTILEOL
COMMFIELD   JSR 	XNXTTAB
UNTILEOL    JSR 	ONEWORD
          	JMP 	UNTILEOL
;
; Skip spaces in the text line.  Out: A = character, Y = index
;
TONXTWRD    LDA 	(SCRAT0),Y
          	INY
          	CMP 	#$20
          	BEQ 	TONXTWRD
          	DEY
          	RTS
;
; X = next tab position (multiple of 8)
;
XNXTTAB    	INX
          	TXA
          	AND 	#$07
          	BNE 	XNXTTAB
          	RTS
;
; Copy one word and the space after it to CRT
; At the end of the line it does not return here, but to the caller of CRTTXTLIN
;
ONEWORD    	CPX 	#$50
          	BCS 	SAVEEOLY
          	LDA 	(SCRAT0),Y
          	BMI 	EOLABORT
          	CMP 	#$09			; TAB?
          	BEQ 	NXTTAB
          	STA 	CRT,X
          	INY
          	INX
          	CMP 	#$20
          	BNE 	ONEWORD
          	RTS
;
EOLABORT   	AND 	#$7F
          	CMP 	#$09
          	BEQ 	SAVEEOLY
          	STA 	CRT,X
SAVEEOLY   	TXA
          	TAY
          	LDX 	#$00
          	PLA
          	PLA
          	RTS
;
NXTTAB     	JSR 	XNXTTAB
          	INY
          	BNE 	ONEWORD
;
          	INX							; never reached
;
; Error entries. In: X = 0. Each INX adds 1, so X = error number at ERR.0
; The first INX above is never reached (it would be error 18)
;
ERR.17     	INX				; checksum error on tape load
ERR.16    	INX				; illegal tape deck number
ERR.15     	INX				; syntax error in >EDIT command
          	INX
          	INX
ERR.12    	INX				; command syntax error or out of range
ERR.11     	INX				; missing parameter
ERR.10     	INX				; overflow in line number renumbering
ERR.F     	INX				; overflow in text file, line not inserted
ERR.E    	INX				; overflow in label file, label not inserted
ERR.D     	INX				; expected hex characters, found none
ERR.C    	INX				; illegal character in label
ERR.B     	INX				; unimplemented addressing mode
ERR.A     	INX				; error in or no operand
ERR.9     	INX				; illegal character in decimal string
ERR.8     	INX				; undefined label
ERR.7    	INX				; .EN pseudo op missing
ERR.6     	INX				; duplicate label
ERR.5     	INX				; label missing in .DE or .DI
ERR.4     	INX				; operand undefined (.BA, .MC, .DS, IFx)
ERR.3     	INX				; illegal pseudo op
ERR.2     	INX				; illegal mnemonic
ERR.1     	INX				; branch out of range
;
; Print error message  !xx AT LINE yyyy/zz   In: X = error number
; Returns if TERM = 0, otherwise back to the command loop. Pass 3 always stops
;
ERR.0     	TXA
          	PHA
          	LDX 	#$00
          	JSR 	INCERRORS
          	LDA 	PASS
          	BPL 	PRERRMSG
          	STA 	TERM				; pass 3: always stop
PRERRMSG   	LDA 	SUPPRESS0
          	STA 	DC
          	STX 	SUPPRESS0
          	LDA 	#$07				; bell
          	JSR 	OUTCHAR
          	JSR 	PRASLNER
          	JSR 	OUTCR
          	LDA 	#'!'
          	JSR 	OUTCHAR
          	PLA
          	JSR 	OUTBYTE
          	TYA
          	PHA
          	LDY 	#MESERROR-MESERROR
          	JSR 	MESSAGE
          	PLA
          	TAY
          	JSR 	PRSPFRST
          	LDA 	#'/'
          	JSR 	OUTCHAR
          	LDA 	HFILENO
          	JSR 	OUTBYTE
          	JSR 	OUTCR
          	LDA 	TERM
          	BNE 	TERMINATE
          	LDA 	DC
          	STA 	SUPPRESS0
          	RTS
;
TERMINATE  	LDA 	#$FF
          	STA 	ERRORS
          	JMP 	MONL0OFF
;
; SCRAT1/2 = SCRAT0
;
SR12SR0    	LDA 	SCRAT0
          	STA 	SCRAT1
          	LDA 	SCRAT0+1
          	STA 	SCRAT2
          	RTS
;
; SCRAT1/2 = end of the text file
;
SR12TPRES  	LDA 	TPRES
          	STA 	SCRAT1
          	LDA 	TPRES+1
          	STA 	SCRAT2
          	RTS
;
; SCRAT3/4 = end of the text file
;
SR34TPRES  	LDA 	TPRES
          	STA 	SCRAT3
          	LDA 	TPRES+1
          	STA 	SCRAT4
          	RTS
;
; SCRAT0 = start of the text file
;
SR0TXST    	LDA 	TXST
          	STA 	SCRAT0
          	LDA 	TXST+1
          	STA 	SCRAT0+1
          	RTS
;
; SCRAT0 = start of the label file
;
SR0STST    	LDA 	STST
          	STA 	SCRAT0
          	LDA 	STST+1
          	STA 	SCRAT0+1
          	RTS
;
; Increment a 16 bit pointer. In: X = 0, Out: X = 0. A is changed
; The INX chain selects the pointer: X*2 is the offset from TPRES
;
INCSCR34   	INX
INCSCR12   	INX
INCSCR0    	INX
          	INX
INCREL     	INX
INCPC     	INX
INCSPRES   	INX
          	TXA
          	ASL 	A
          	TAX
          	INC 	TPRES,X
          	BNE 	INCOK
          	INC 	TPRES+1,X
INCOK     	LDX 	#$00
          	RTS
;
; Decrement a 16 bit pointer, as INCSCR34
;
DECSCR34   	INX
DECSCR12   	INX
          	INX
          	INX
DECREL     	INX
          	INX
          	INX
          	TXA
          	ASL 	A
          	TAX
DECTPRES   	DEC 	TPRES,X
          	LDA 	TPRES,X
          	CMP 	#$FF
          	BNE 	DECOK
          	DEC 	TPRES+1,X
DECOK     	LDX 	#$00
          	RTS
;
; As NXTWORD, but skip !!! or ... first. The 2 bytes after ! or . are a sequence
; number, and one of them could be a space
; FIX: ... was not skipped here. Number 32 is a space, and gave error 2 at the 32nd
; call of a macro with ...LABEL
;
NXTWSK     	LDA 	CRT,Y
          	CMP 	#'!'
          	BEQ 	SKIP3
          	BNE 	COMP				; FIX: was NXTWORD
;
; As NXTWORD, but skip ... first
;
COMP     	LDA 	CRT,Y
          	CMP 	#'.'
          	BNE 	NXTWORD
SKIP3     	INY
          	INY
          	INY
;
; Skip the rest of this word and the spaces after it
;
NXTWORD    	JSR 	NXTSPACE
;
; Skip spaces
; In : Y = index in CRT
; Out: Y = index, A = character.  C=1 and Y=$50 at the end of the line
;
NXTLETTER  	LDA 	CRT,Y
          	INY
          	CPY 	#$50
          	BCS 	RET1
          	CMP 	#' '
          	BEQ 	NXTLETTER
          	DEY
RET1     	RTS
;
; Find the next space.  Out: as NXTLETTER
;
NXTSPACE   	LDA 	CRT,Y
          	INY
          	CPY 	#$50
          	BCS 	RET2
          	CMP 	#$20
          	BNE 	NXTSPACE
          	DEY
RET2     	RTS
;
; Print a text that ends with 0.  In: Y = text - MESERROR
;
MESSAGE    	LDA 	MESERROR,Y
          	BNE 	MESSDO
          	RTS

MESSDO     	JSR 	OUTCHAR
          	INY
          	BNE 	MESSAGE
;
MESERROR 	.TEXT 	" AT LINE"
			.BYTE 	$00
MESLABS 	.BYTE 	$0D, $0A, $0A, $0A
			.TEXT	"LABEL FILE:  "
			.TEXT 	"[ / = EXTERNAL ]"
			.BYTE 	$0D, $0A, $0A, $00
MESPASS2 	.TEXT 	"READY FOR PASS 2"
			.BYTE 	$0D, $0A, $00
MESPAGE 	.TEXT 	"PAGE "
			.BYTE	$00
MESCOLD 	.BYTE 	$0D, $0A
			.TEXT	"C 1979 BY C. MOSER"
			.BYTE	$0D, $0A, $0D, $0A, $00
;
; Print the line buffer.  In: Y = index of the last character.  Out: X = 0
;
PRCRT     	LDX 	#$00
PRCRTNXT   	TXA
          	PHA
          	LDA 	CRT,X
          	JSR 	OUTCHAR
          	PLA
          	TAX
          	INX
          	DEY
          	BPL 	PRCRTNXT
          	LDX 	#$00
          	RTS
;
; Print > and read a line in CRT
; Out: ADDPAD = length + 1.  Line longer than 80: bell, last character is dropped
;
INLINE     	STX 	SUPPRESS0
PROMPT     	LDA 	#'>'
          	JSR 	OUTCHAR
          	JSR 	CLRCRTBUF
INCHALNE   	JSR 	INSAVXY
          	CMP 	#$0D			; CR
          	BNE 	TSTBS
GOTALINE   	INY
          	STY 	 ADDPAD
          	RTS
;
; Editing keys: backspace, rubout, ^X = new line, TAB
;
CURSBACK   	JSR 	OUTCHAR
TSTBS     	CMP 	#$08			; backspace?
          	BEQ 	CRTBACK
          	CMP 	#$7F
          	BNE 	TSTLINDEL
          	LDA 	#$5C
          	JSR 	OUTCHAR
CRTBACK    	DEY
          	BMI 	LINEAGN
          	LDA 	#' '
          	STA 	CRT,Y
          	JMP 	INCHALNE
;
LINEAGN 	JSR 	OUTCR
          	LDA 	AU
          	BEQ 	INLINE
          	JSR 	PRFIRST
          	JMP 	PROMPT
;
TSTLINDEL  	CMP 	#$18			; CTRL-X? Cancel?
          	BEQ 	LINEAGN
          	STA 	CRT,Y
          	CMP 	#$09			; tab?
          	BEQ 	PRTAB
          	INY
TSTLNOVFL  	CPY 	#$50
          	BCC 	INCHALNE
          	LDA 	#$07			; bell
          	JSR 	OUTCHAR
BSCHAR     	LDA 	#$08
          	BNE 	CURSBACK
;
; Print spaces to the next tab position, the tab stays one character in CRT.
; FIX: the original jumped back to BSCHAR, which wiped out the tab
;
PRTAB     	TYA
          	PHA
PRTABSP    	JSR 	OUTSP
          	INY
          	TYA
          	AND 	#$07
          	BNE 	PRTABSP
          	PLA
          	TAY
          	INY
          	JMP 	TSTLNOVFL		; FIX: was BSCHAR
;
; Fill CRT with spaces.  Out: Y = 0
;
CLRCRTBUF  	LDY 	#$55
          	LDA 	#' '
CLRCRTDO   	STA 	CRT,Y
          	DEY
          	BPL 	CLRCRTDO
          	INY
          	RTS
;
PRSPFRST   	JSR 	OUTSP
;
; Print line number FIRST.  PRSPFRST prints a space first
;
PRFIRST    	LDA 	FIRST+1
          	JSR 	OUTBYTE
          	LDA 	FIRST
          	JSR 	OUTBYTE
          	RTS
;
; Get a number from CRT, only the last 4 digits count
; In : X = destination - TXST, Y = index in CRT
;      HEXDEC = 0: hex digits allowed, else stop after a hex letter
; Out: SCRAT1 <> 0 if there was a hex letter, SCRAT2 = number of digits, X = 0
;
PARM     	LDA 	#$00
          	STA 	TXST,X
          	STA 	TXST+1,X
          	STA 	SCRAT1
          	STA 	SCRAT2
PARMGET   	JSR 	GETCRTHX
          	BNE 	PARMNITST
          	LDX 	#$00
          	RTS
;
PARMNITST  	PHA
          	LDA 	SCRAT1
          	BEQ 	PARMNIBOK
          	LDA 	HEXDEC
          	BEQ 	PARMNIBOK
          	LDX 	#$00
          	PLA
          	RTS

PARMNIBOK   INY
          	TYA
          	PHA
          	LDY 	#$04
PARMNIBIN  	ASL 	TXST,X
          	ROL 	TXST+1,X
          	DEY
          	BNE 	PARMNIBIN
          	PLA
          	TAY
          	PLA
          	ORA 	TXST,X
          	STA 	TXST,X
          	JMP 	PARMGET
;
; Get a hex digit from CRT,Y.  Out: A = 0-F, Z=0.  Z=1 if it is no hex digit
;
GETCRTHX   	JSR 	GETCRTUP
          	CMP 	#'0'
          	BCC 	NOTHEX
          	CMP 	#':'
          	BCC 	NUMHEX
          	CMP 	#'A'
          	BCC 	NOTHEX
          	CMP 	#'G'
          	BCS 	NOTHEX
          	AND 	#$0F
          	CLC
          	ADC 	#$09
          	INC 	SCRAT1
NUMHEX     	AND 	#$0F
          	INC 	SCRAT2
          	RTS

NOTHEX     	LDA 	#$00
          	RTS
;
; A = character at CRT,Y in upper case
;
GETCRTUP   	LDA 	CRT,Y
;
; Change A to upper case
;
UPPERCASE     	CMP 	#'a'
          	BCC 	NOTLOWER
          	CMP 	#'{'
          	BCS 	NOTLOWER
          	AND 	#$DF				; mask to upper case
NOTLOWER   	RTS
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
SRCHCOM    	LDA 	#$00
          	BEQ 	STRTSRCH
SRCHMNEM   	LDA 	#$01
          	BNE 	STRTSRCH
SRCHMODS   	LDA 	#$FF
STRTSRCH   	STA 	SCRAT3
          	STY 	SCRAT4
CONTSRCH   	LDY 	SCRAT4
CMPNXT     	LDA 	SCRAT3
          	BEQ 	CMPCOM
          	BPL 	CMPMODS
          	LDA 	MNEMMODS,X
          	BNE 	COMPARE
          	RTS
;
CMPMODS    	LDA 	MNEMTABLE,X
          	BNE 	COMPARE
          	RTS
CMPCOM     	LDA 	COMTABLE,X
          	BNE 	COMPARE
          	RTS

COMPARE     STA 	ADDPAD
          	JSR 	GETCRTUP
          	CMP 	ADDPAD
          	PHP
          	TYA
          	SEC
          	SBC 	SCRAT4
          	INY
          	INX
          	PLP
          	BEQ 	MATCH23
          	CMP 	#$01
          	BEQ 	FALSE2ND
          	CMP 	#$02
          	BEQ 	FALSE3TH
          	INX
FALSE2ND   	INX
FALSE3TH   	INX
          	LDA 	SCRAT3
          	BMI 	SKIPOPS
          	BNE 	CONTSRCH
          	JMP 	CONTSRCH
;
; Not this one: skip the opcodes, the count is in the low nibble of the first byte
;
SKIPOPS    	LDA 	MNEMMODS-1,X
          	AND 	#$0F
          	STX 	SCRAT2
          	SEC
          	ADC 	SCRAT2
          	TAX
          	JMP 	CONTSRCH
;
MATCH23    	PHA
          	LDA 	SCRAT3
          	BNE 	MATCH3
          	PLA
          	CMP 	#$01
          	BNE 	CMPNXT
          	BEQ 	MATCHOK
MATCH3     	PLA
          	CMP 	#$02
          	BNE 	CMPNXT
MATCHOK    	LDA 	SCRAT3
          	BEQ 	XPSEUCOM
          	STX 	PNTR
          	RTS
;
; Command or pseudo op found: remove the return address and jump to the routine
;
XPSEUCOM   LDA 		COMTABLE,X
          	STA 	SCRAT3
          	LDA 	COMTABLE+1,X
          	STA 	SCRAT4
          	PLA
          	PLA
          	CPX 	#PSEUTABLE-COMTABLE	; pseudo op: operand starts here
          	BCS 	EXPSEU
          	JSR 	NXTWORD
          	JMP 	EXCOM
;
EXPSEU     	JSR 	NXTLETTER
EXCOM     	LDX 	#$00
          	JMP 	(SCRAT3)
;
; Command table
;
COMTABLE
			.TEXT "BR"
			.WORD  BREAK		; >BREAK        to the monitor
			.TEXT "CL"
			.WORD  CLEAR		; >CLEAR        clear text file, tape decks off
			.TEXT "PU"
			.WORD  PUT			; >PUT Fw x y   save lines; PUT X = end mark
			.TEXT "FO"
			.WORD  FORMAT1		; >FORMAT SET n / CLEAR
			.TEXT "PR"
			.WORD  PRINTP		; >PRINT x y    or PRINT / = last line
			.TEXT "AU"
			.WORD  AUTO			; >AUTO n       auto line numbering
			.TEXT "AS"
			.WORD  ASSMBLE		; >ASSEMBLE LIST x
			.TEXT "PA"
			.WORD  PASS1		; >PASS         second pass
			.TEXT "RU"
			.WORD  RUN			; >RUN label
			.TEXT "MA"
			.WORD  MANUSCR		; >MANUSCRIPT SET / CLEAR
			.TEXT "OU"
			.WORD  OUTPUT		; >OUTPUT Fw    relocatable object file
			.TEXT "ON"
			.WORD  ON			; >ON n         tape motor on
			.TEXT "OF"
			.WORD  OFF			; >OFF n        tape motor off
			.TEXT "HA"
			.WORD  HARD			; >HARD SET / CLEAR / PAGE n
			.TEXT "GE"
			.WORD  GET1			; >GET Fx y     or GET APPEND
			.TEXT "LA"
			.WORD  LABELS		; >LABELS       print label file
			.TEXT "ED"
			.WORD  EDIT			; >EDIT /s1/s2/ or EDIT n
			.TEXT "NU"
			.WORD  NUMBER		; >NUMBER x y   renumber
			.TEXT "DE"
			.WORD  DELETE		; >DELETE x y
			.TEXT "FI"
			.WORD  FIND			; >FIND /s1/ x y
			.TEXT "MO"
			.WORD  MOVE			; >MOVE x y z   y-z to after x
			.TEXT "CO"
			.WORD  COPY			; >COPY x y z   y-z to after x
			.TEXT "SE"
			.WORD  SET			; >SET ts te ls le bs
			.TEXT "US"
			.WORD USRVECTOR		; >USER         jump to $0003
			.TEXT "DU"
			.WORD  DUPLCT		; >DUPLICATE Fw copy tape 1 to 0
			.TEXT "EN"
			.WORD  ENTER		; >ENTER name   disk output file
			.TEXT "LO"
			.WORD  LOOKUP		; >LOOKUP name  disk input file
			.TEXT "DC"
			.WORD  DISCCOM		; >DC string    disk command
;
 			.BYTE 	$00, $00, $00, $00, $00
			.BYTE 	$00, $00, $00, $00, $00
			.BYTE 	$00
;
; Part of the branch range check, see BRA11
;
BRA1     	BNE 	BRA2
          	PLA
          	JMP 	BRA
;
BRA2     	PLA
          	JMP 	RANGEER
;
PSEUTABLE
			.TEXT 	"SI"
			.WORD 	SI			; .SI  store internal address
			.TEXT 	"BA"
			.WORD 	BA			; .BA  begin assembly at
			.TEXT 	"EN"
			.WORD 	EN			; .EN  end of source
			.TEXT 	"BY"
			.WORD 	BY			; .BY  store bytes
			.TEXT 	"SE"
			.WORD 	SE			; .SE  store external address
			.TEXT 	"DI"
			.WORD 	DI			; .DI  define internal label
			.TEXT 	"LS"
			.WORD 	LS			; .LS  listing on
			.TEXT 	"LC"
			.WORD 	LC			; .LC  listing off
			.TEXT 	"MC"
			.WORD 	MC			; .MC  store object code at
			.TEXT 	"OC"
			.WORD 	OC			; .OC  do not store object code
			.TEXT 	"OS"
			.WORD 	OS			; .OS  store object code
			.TEXT 	"CE"
			.WORD 	CE			; .CE  continue after errors
			.TEXT 	"CT"
			.WORD 	CT			; .CT  source continues on tape
			.TEXT 	"RS"
			.WORD 	RS			; .RS  relocator on
			.TEXT 	"DE"
			.WORD 	DE			; .DE  define external label
			.TEXT 	"RC"
			.WORD 	RC			; .RC  relocator off
			.TEXT 	"DS"
			.WORD 	DS			; .DS  define storage
			.TEXT 	"ES"
			.WORD 	ES			; .ES  list macro object code
			.TEXT 	"EC"
			.WORD 	EC			; .EC  do not list macro object code
			.TEXT 	"EJ"
			.WORD 	EJ			; .EJ  eject page
			.TEXT 	"MD"
			.WORD 	MD			; .MD  macro definition
			.TEXT 	"ME"
			.WORD 	ME			; .ME  macro end
			.TEXT 	"MG"
			.WORD 	MG			; .MG  macro global file
;
			.BYTE	$00, $00, $00, $00, $00
			.BYTE	$00, $00, $00, $00, $00
			.BYTE	$00, $00, $00, $00, $00
			.BYTE	$00, $00, $00, $00, $00
			.BYTE   $00

;
MODACCU 	.TEXT 	"A "
			.WORD	ACCU		; accumulator
			.BYTE 	$00
;
MODIND 		.TEXT 	") "
			.WORD 	INDABS		; (abs), only JMP
			.BYTE 	$00
;
; Instructions with one opcode
;
MNEMTABLE
			.TEXT 	"TAX"
			.BYTE	$AA
			.TEXT "TAY"
			.BYTE	$A8
			.TEXT "TSX"
			.BYTE	$BA
			.TEXT "TXA"
			.BYTE	$8A
			.TEXT "TXS"
			.BYTE	$9A
			.TEXT "TYA"
			.BYTE	$98
			.TEXT "CLC"
			.BYTE	$18
			.TEXT "CLD"
			.BYTE	$D8
			.TEXT "CLI"
			.BYTE	$58
			.TEXT "CLV"
			.BYTE	$B8
			.TEXT "SEC"
			.BYTE	$38
			.TEXT "SED"
			.BYTE	$F8
			.TEXT "SEI"
			.BYTE	$78
 			.TEXT "NOP"
			.BYTE	$EA
 			.TEXT "RTI"
			.BYTE	$40
 			.TEXT "RTS"
			.BYTE	$60
 			.TEXT "DEX"
			.BYTE	$CA
 			.TEXT "DEY"
			.BYTE	$88
 			.TEXT "INX"
			.BYTE	$E8
 			.TEXT "INY"
			.BYTE	$C8
 			.TEXT "PHA"
			.BYTE	$48
 			.TEXT "PHP"
			.BYTE	$08
 			.TEXT "PLA"
			.BYTE	$68
 			.TEXT "PLP"
			.BYTE	$28
 			.TEXT "BRK"
			.BYTE	$00
;
			.BYTE 	$00
;
; Branch instructions
;
MNEMBRA
			.TEXT  "BCC"
			.BYTE 	$90
			.TEXT  "BCS"
			.BYTE 	$B0
			.TEXT  "BEQ"
			.BYTE 	$F0
			.TEXT  "BMI"
			.BYTE 	$30
			.TEXT  "BNE"
			.BYTE 	$D0
			.TEXT  "BPL"
			.BYTE 	$10
			.TEXT  "BVC"
			.BYTE 	$50
			.TEXT  "BVS"
			.BYTE 	$70

			.BYTE $00
;
; Instructions with more addressing modes
;   3 bytes  name
;   1 byte   bits 7-4: modes 1-4,  bits 3-0: number of opcodes that follow
;   1 byte   bits 7-0: modes 5-12
;   n bytes  opcodes, for each bit that is 1
; Modes: 1 abs    2 abs,X   3 abs,Y   4 (abs)
;        5 zp     6 zp,X    7 zp,Y    8 (zp),Y   9 (zp,X)  11 immediate  12 accu
;
MNEMMODS  	.TEXT  "ROR"
			.BYTE	%11000000+5
			.BYTE	%11000001
 			.BYTE  $6E,$7E,$66,$76,$6A
;
 			.TEXT  "ADC"
			.BYTE  %11100000+8
			.BYTE  %11011010
 			.BYTE $6D, $7D, $79, $65,  $75,  $71, $61 , $69
;
 			.TEXT  "AND"
			.BYTE  %11100000+8
			.BYTE  %11011010
 			.BYTE $2D , $3D , $39 , $25 , $35 , $31 , $21 , $29
;
 			.TEXT  "ASL"
			.BYTE  %11000000+5
			.BYTE  %11000001
 			.BYTE $0E , $1E , $06 , $16 , $0A
;
 			.TEXT  "BIT"
			.BYTE  %10000000+2
			.BYTE  %10000000
 			.BYTE $2C , $24
;
 			.TEXT  "CMP"
			.BYTE  %11100000+8
			.BYTE  %11011010
 			.BYTE $CD , $DD ,$D9 , $C5 , $D5 , $D1 , $C1 , $C9
;
 			.TEXT  "CPX"
			.BYTE  %10000000+3
			.BYTE  %10000010
 			.BYTE $EC , $E4 , $E0
;
 			.TEXT  "CPY"
			.BYTE  %10000000+3
			.BYTE  %10000010
 			.BYTE $CC , $C4 , $C0
;
 			.TEXT  "DEC"
			.BYTE  %11000000+4
			.BYTE  %11000000
 			.BYTE $CE , $DE , $C6 , $D6
;
 			.TEXT  "EOR"
			.BYTE  %11100000+8
			.BYTE  %11011010
 			.BYTE $4D , $5D , $59 , $45 , $55 , $51 , $41 , $49
;
 			.TEXT  "INC"
			.BYTE  %11000000+4
			.BYTE  %11000000
 			.BYTE  $EE , $FE , $E6 , $F6
;
 			.TEXT  "JMP"
			.BYTE  %10010000+2
			.BYTE  %00000000
 			.BYTE  $4C , $6C
;
 			.TEXT  "LDA"
			.BYTE  %11100000+8
			.BYTE  %11011010
			.BYTE  $AD , $BD , $B9 , $A5 , $B5 , $B1 , $A1 , $A9
;
; 			.BYTE  $AE , $BE , $A6 , $B6 , $A2						;65C02?
;
			.TEXT 	"LDX"
			.BYTE	%10100000+5
			.BYTE	%10100010
			.BYTE 	$AE, $BE, $A6, $B6, $A2
;
 			.TEXT  "LDY"
			.BYTE  %11000000+5
			.BYTE  %11000010
 			.BYTE  $AC, $BC, $A4, $B4, $A0
;
; LSR has 5 modes but only 4 opcodes. For LSR A the next byte is used: the J of
; JSR is $4A, the opcode of LSR A.  Keep LSR in front of JSR!
;
 			.TEXT  "LSR"
			.BYTE  %11000000+4
			.BYTE  %11000001
 			.BYTE  $4E , $5E , $46 , $56
;
 			.TEXT  "JSR"
			.BYTE  %10000000+1
			.BYTE  %00000000
 			.BYTE  $20
;
 			.TEXT  "ORA"
			.BYTE  %11100000+8
			.BYTE  %11011010
 			.BYTE  $0D , $1D , $19 , $05 , $15 , $11 , $01 , $09
;
 			.TEXT  "ROL"
			.BYTE  %11000000+5
			.BYTE  %11000001
 			.BYTE  $2E , $3E , $26 , $36 , $2A
;
 			.TEXT  "SBC"
			.BYTE  %11100000+8
			.BYTE  %11011010
 			.BYTE  $ED , $FD , $F9 , $E5 , $F5 , $F1 , $E1 , $E9
;
 			.TEXT  "STA"
			.BYTE  %11100000+7
			.BYTE  %11011000
 			.BYTE  $8D , $9D , $99 , $85 , $95 , $91 , $81
;
 			.TEXT  "STX"
			.BYTE  %10000000+3
			.BYTE  %10100000
 			.BYTE  $8E , $86 , $96
;
 			.TEXT  "STY"
			.BYTE  %10000000+3
			.BYTE  %11000000
 			.BYTE  $8C , $84 , $94
;
 			.BYTE $00
;
; .MG: macro global, the next files are loaded after this one
;
MG      	INC 	MGFLAG
          	JMP 	ASGOON
;
; .DS n: skip n bytes. Pass 3 writes $7F and the size
;
DS         	LDA 	TLIST
          	BEQ 	BLOCKSIZE
          	LDA 	PASS
          	CMP 	#$01
          	BNE 	BLOCKSIZE
          	LDA 	MACEXPAND
          	BNE 	BLOCKSIZE
          	JSR 	PRPC
          	LDA 	#$05				; listing: address printed, column 5
          	STA 	LNINDEX
BLOCKSIZE  	JSR 	OPERTST
          	LDA 	ADDPAD
          	BEQ 	EXDS
          	STY 	TERM
          	JMP 	ERR.4			;OPERAND UNDEFINED
;
EXDS     	LDA 	PROCADDRS
          	CLC
          	ADC 	PC
          	STA 	PC
          	LDA 	PROCADDRS+1
          	ADC 	PC+1
          	STA 	PC+1
          	LDA 	PROCADDRS
          	CLC
          	ADC 	REL
          	STA 	REL
          	LDA 	PROCADDRS+1
          	ADC 	REL+1
          	STA 	REL+1
          	LDA 	PASS
          	BPL 	ASGOON1
          	LDA 	#$7F				; directive: .DS
          	INC 	HEXDEC
          	JSR 	STPROB
          	LDA 	PROCADDRS
          	INC 	HEXDEC
          	JSR 	STPROB
          	LDA 	PROCADDRS+1
          	INC 	HEXDEC
          	JSR 	STPROB
ASGOON1    	JMP 	ASGOON
;
; .EJ: new page on the printer
;
EJ         	LDA 	PASS
          	BEQ 	ASGOON2
          	BMI 	ASGOON2
          	LDA 	TLIST
          	BEQ 	ASGOON2
          	LDA 	PRINTCTL
          	BEQ 	ASGOON2
          	JSR 	HAPAGE
ASGOON2    	JMP 	ASGOON
;
; .RS: relocator on
;
RS         	LDA 	#$5F				; directive: relocator on
          	JMP 	P3RDIR
;
; .CE: continue after errors
;
CE         	STX 	TERM
          	BEQ 	ASGOON3
;
; .OS: store object code.  Y is not 0 here, so STY sets the switch
;
OS         	STY 	OSTORE
          	BEQ 	ASGOON3
;
; .OC: do not store object code
;
OC         	STX 	OSTORE
          	BEQ 	ASGOON3
;
; .CT: source continues on tape
;
CT         	STY 	CONTAPE
          	BEQ 	ASGOON3
;
; .LS: listing on
;
LS         	STY 	TLIST
          	BEQ 	ASGOON3
;
; .LC: listing off
;
LC         	STX 	TLIST
ASGOON3    	JMP 	ASGOON
;
; .SI address: store an internal address
;
SI         	JSR 	OPERTST
          	INC 	EXT
          	JMP 	SEILOW
;
; .SE address: store an external address
;
SE         	JSR 	OPERTST
          	LDX 	#$00
          	STX 	EXT
          	JMP 	SEILOW
;
; .BA address: set PC and REL. A label on this line gets the new address
; In pass 3 the buffer is written, because each record starts with its address
;
BA         	LDA 	SCRAT0
          	PHA
          	LDA 	SCRAT0+1
          	PHA
          	JSR 	OPERTST
          	LDA  	ADDPAD
          	BEQ 	EXBA
          	STY 	TERM
          	JMP 	ERR.4

EXBA     	PLA
          	STA 	SCRAT0+1
          	PLA
          	STA 	SCRAT0
          	LDA 	PROCADDRS
          	STA 	PC
          	STA 	REL
          	LDA 	PROCADDRS+1
          	STA 	PC+1
          	STA 	REL+1
          	LDA 	CRT
          	CMP 	#' '
          	BEQ 	BAP3
          	LDA 	PASS
          	BNE 	BAP3
          	JSR 	CHNGEVALUE
BAP3     	LDA 	PASS
          	BPL 	ASGOON4
          	JSR 	PUTRBUFR
ASGOON4    	JMP 	ASGOON
;
; .MC address: store the object code at another address, PC does not change
;
MC         	LDA 	TERM
          	PHA
          	STY 	TERM
          	JSR 	OPERTST
          	PLA
          	STA 	TERM
          	LDA 	PROCADDRS
          	STA 	REL
          	LDA 	PROCADDRS+1
          	STA 	REL+1
          	JMP 	ASGOON
;
BYOPER     	JSR 	OPERTST
          	LDA 	PROCADDRS
          	JSR 	BYSTORE
BYDONE     	JSR 	NXTLETTER
          	CPY 	#$50
          	BCS 	ASGOON4
          	BCC 	BYOPRS
;
; .BY: store bytes and 'strings'
;
BY         	CPY 	#$50
          	BCC 	BYOPRS
OPER      	JSR 	ERR.A
          	JMP 	ASGOON
;
BYOPRS     	CMP 	#$3B			; ';'
          	BEQ 	ASGOON4
          	CMP 	#$27			; '
          	BNE 	BYOPER
BYSTRING   	INY
          	CPY 	#$50
          	BCS 	OPER
          	LDA 	CRT,Y
          	CMP 	#$27			; '
          	BNE 	BYNXTCH
          	INY
          	BNE 	BYDONE
;
BYNXTCH    	JSR 	BYSTORE
          	CLV
          	BVC 	BYSTRING
;
; Store a data byte. Pass 3 writes $3F first
;
BYSTORE    	PHA
          	LDA 	PASS
          	BPL 	BYSTDAT
          	LDA 	#$3F				; directive: data byte
          	INC 	HEXDEC
          	JSR 	STPROB
BYSTDAT    	PLA
          	JSR 	STPROB
          	RTS
;
; label .DI value: internal label
;
DI         	JSR 	DEFLAB
          	JSR 	CHNGEVALUE
          	JMP 	ASGOON
;
; label .DE value: external label. In pass 1 a / is inserted before the name
;
DE         	JSR 	DEFLAB
          	BNE 	EXTMARKED
          	LDY 	#$01
MARKEXT    	INY
          	LDA 	(SAVE),Y
          	BPL 	MARKEXT
INSERT     	LDA 	(SAVE),Y			; shift the name 1 position
          	INY
          	STA 	(SAVE),Y
          	DEY
          	DEY
          	CPY 	#$01
          	BNE 	INSERT
          	INY
          	LDA 	#$2F				; / = external
          	STA 	(SAVE),Y
          	JSR 	INCSPRES
          	JSR 	STEND0
EXTMARKED  	JSR 	CHNGEVALUE
          	JMP 	ASGOON
;
; For .DE and .DI: get operand and label.  Out: SAVE = address of the label
; entry (2 bytes, uses DC too), Z=1 in pass 1
;
DEFLAB     	JSR 	OPERTST
          	LDA 	CRT
          	CMP 	#$20
          	BNE 	LABWHERE
          	JSR 	ERR.5
          	JMP 	ASGOON
;
LABWHERE   	LDY 	#$00
          	JSR 	EVLABEX
          	LDA 	SCRAT0
          	STA 	SAVE
          	LDA 	SCRAT0+1
          	STA 	SAVE+1
          	LDA 	PASS
          	BEQ 	RETZIFP1
          	STX 	EXT
          	LDA 	#$FF
RETZIFP1   	RTS
;
; Value of the label at SAVE = PROCADDRS
;
CHNGEVALUE 	LDY 	#$00
          	LDA 	PROCADDRS
          	STA 	(SAVE),Y
          	INY
          	LDA 	PROCADDRS+1
          	STA 	(SAVE),Y
          	RTS
;
; .EN: check for open macros and conditions, then start pass 2 or stop
;
EN         	JSR 	PRASLIN
          	LDA 	MACEXPAND
          	BNE 	MACEXPEN
          	LDA 	CONDSUP
          	BNE 	CONSUPEN
          	LDA 	MACSUPPRS
          	BNE 	MACDEFEN
          	BEQ 	EXEN
;
MACEXPEN   	LDX 	#$21
          	BNE 	ERR01				;MACRO IN EXP STATE AT .EN
;
CONSUPEN   	LDX 	#$22
          	BNE 	ERR01
;
MACDEFEN   	LDX 	#$23
ERR01     	JSR 	ERR.0				;MACRO DEF INCOMPLETE AT .EN
EXEN     	LDA 	PASS
          	BEQ 	STRTPASS2
          	BMI 	ENPASS3
          	LDA 	TLIST
          	JMP 	ENPASS2
;
ENPASS3    	JSR 	PUTRBUFR
          	JMP 	MONL0OFF
;
STRTPASS2  	INC 	PASS
          	LDA 	CONTAPE
          	BEQ 	ASAUTOP2
          	JSR 	TD0OFW
          	LDY 	#MESPASS2-MESERROR	; READY FOR PASS 2
          	JSR 	MESSAGE
          	JMP 	MONL0OFF
;
; >OUTPUT Fw: pass 3, write a relocatable object file to tape 0 or disk
;
OUTPUT     	STX 	RECPOINT
          	JSR 	GETFILNO
          	STX 	HEXDEC
          	LDX 	#$FF
          	STX 	PASS
          	STX 	LAST
;
; Start of a pass: find the first line again
;
ASAUTOP2   	LDA 	ASLNSV
          	STA 	FIRST
          	LDA 	ASLNSV+1
          	STA 	FIRST+1
          	JSR 	FINDLNGE
;
; Start of a pass: reset stack and variables, PC = $0200
;
ASSEMBLE   	LDX 	#$00
          	STX 	LN2BOUT
          	STX 	ERRORS+1
          	STX 	ERRORS
          	LDX 	#$FF
          	TXS
          	INX
          	STX 	OSTORE
          	STX 	MGFLAG
          	LDA 	TXST
          	STA 	MGADDR
          	LDA 	TXST+1
          	STA 	MGADDR+1
          	LDA 	#$01
          	STA 	FILESEQ
          	STX 	FILESEQ+1
          	STX 	MACSEQ
          	STX 	MACSEQ+1
          	STX 	MACSUPPRS
          	STX 	MACEXPAND
          	STX 	CONDSUP
          	STX 	LSTEXPOB
          	LDA 	#$00
          	STA 	PC					; default address $0200
          	STA 	REL
          	LDA 	#$02
          	STA 	PC+1
          	STA 	REL+1
          	LDA 	PASS
          	BPL 	ASNEW
          	JSR 	RESETRBUF
          	JMP 	ASNEW
;
; Every line and pseudo op ends here: go to the next line
; The address of the current line is on the stack (high, low). A macro call adds
; the address of the .MD line, .ME drops it and so returns to the calling line
;
ASGOON     	LDX 	#$00
          	PLA
          	STA 	SCRAT0
          	PLA
          	STA 	SCRAT0+1
          	JSR 	NXTLILA
;
; Assemble the line at SCRAT0. At the end of the text load the next file (.CT)
;
ASNEW     	LDA 	SCRAT0+1
          	PHA
          	LDA 	SCRAT0
          	PHA
          	STX 	EXT
          	JSR 	GETFRSTCH
          	BNE 	ASLINE
          	LDA 	MACSUPPRS
          	BEQ 	INCFILSEQ
          	LDX 	#$27
          	JSR 	ERR.0				;MACRO DEF OVERLAPS FILE-BOUND
INCFILSEQ  	INC 	FILESEQ
          	BNE 	TSTCTAPE
          	INC 	FILESEQ+1
          	BNE 	TSTCTAPE
          	LDX 	#$2F
          	JSR 	ERR.0				;OVRFLW IN FILE SEQ COUNT
TSTCTAPE   	LDA 	CONTAPE
          	BNE 	NXTFILE
          	LDA 	#$01
          	STA 	TERM
          	JMP 	ERR.7
;
; Load the next source file from tape 1 or disk, after the .MG file if any
;
NXTFILE    	JSR 	PRASLIN
          	JSR 	OUTCR
          	JSR 	OUTCR
          	JSR 	OUTCR
          	LDA 	MGFLAG
          	BEQ 	NOMG
          	LDA 	TPRES
          	STA 	MGADDR
          	LDA 	TPRES+1
          	STA 	MGADDR+1
NOMG      	LDA 	#$00
          	STA 	MGFLAG
          	LDA 	MGADDR
          	STA 	TPRES
          	LDA 	MGADDR+1
          	STA 	TPRES+1
          	STX 	FILENO
          	JSR 	GSA
          	LDA 	#$00
          	STA 	HEXDEC
          	LDA 	ASLNSV
          	STA 	FIRST
          	LDA 	ASLNSV+1
          	STA 	FIRST+1
          	LDA 	MGADDR
          	STA 	SCRAT0
          	LDA 	MGADDR+1
          	STA 	SCRAT0+1
          	LDX 	#$FF
          	TXS
          	INX
          	JMP 	ASNEW
;
; Assemble one line. In: SCRAT0 = address, also on the stack
;
ASLINE     	LDX 	#$00
          	LDA 	TLIST
          	BEQ 	TERMNTYET
          	JSR 	PRASLIN
          	LDA 	PASS
          	CMP 	#$01
          	BNE 	TERMNTYET
          	LDA 	MACEXPAND
          	BEQ 	TERMLLINE
          	LDA 	LSTEXPOB
          	BEQ 	TERMNTYET
TERMLLINE   JSR 	OUTCR
TERMNTYET  	JSR 	CRTTXTLIN
          	STY 	LINELEN
          	INC 	LN2BOUT
          	LDY 	#$00
          	LDA 	CRT,Y
          	CMP 	#$3B				; ';'
          	BEQ 	MACRINP
          	JSR 	NXTWORD
MACRINP    	STX 	MACSRCH
          	LDA 	MACSUPPRS
          	BEQ 	ASSUPR
          	LDX 	#ATMEMDEN-ATCOND	; only .ME, .MD and .EN
          	JSR 	SRCHAT
          	JMP 	ASGOON
;
ASSUPR     	LDA 	CONDSUP
          	BEQ 	CMNTONLY
          	LDX 	#ATSTARS-ATCOND		; only *** and .EN
          	JSR 	SRCHAT
          	JMP 	ASGOON
;
; Label field. Labels are only stored in pass 1
;
CMNTONLY    LDY 	#$00
          	LDA 	CRT,Y
          	CMP 	#$3B
          	BNE 	NEWLAB
ASGOON5    	JMP 	ASGOON

NEWLAB     	CMP 	#$20
          	BEQ 	NONEWLAB
          	LDA 	PASS
          	BNE 	NONEWLAB
          	JSR 	NEWLABEL
NONEWLAB   	JSR 	NXTWSK
          	LDA 	CRT,Y
          	CMP 	#$3B				; ';'
          	BEQ 	ASGOON5
          	CPY 	#$50
          	BCS 	ASGOON5
          	CMP 	#'.'
          	BNE 	MNEM
          	INY
          	LDA 	CRT+2,Y				; 2 characters, then a space?
          	CMP 	#$20
          	BEQ 	FIEXPSEU
PSEUER     	JSR 	ERR.3
          	JMP 	ASGOON
FIEXPSEU   	LDX 	#PSEUTABLE-COMTABLE	; pseudo ops only
          	JSR 	SRCHCOM
          	LDX 	#$00
          	JMP 	PSEUER
;
; Mnemonic field: conditional operators and macros have no space at position 4,
; or are not found in the tables
;
MNEM     	LDA 	CRT+3,Y
          	CMP 	#$20
          	BNE 	IFPSEU
          	JSR 	SRCHMNEM
          	BEQ 	BRA0
          	LDA 	MNEMTABLE,X
LASTOB     	JSR 	STPROB
          	JMP 	ASGOON
;
; Branch instructions: operand - PC - 2 must be from -128 to 127
; (PC is already 1 higher because of the opcode, CLC takes off 1 more)
;
BRA0     	LDX 	#MNEMBRA-MNEMTABLE	; branches only
          	JSR 	SRCHMNEM
          	BEQ 	MOD
          	LDA 	MNEMTABLE,X
          	JSR 	STPROB
          	JSR 	NXTWORD
          	LDA 	PASS
          	BEQ 	LASTOB1
          	JSR 	OPERTST
          	CLC							; C=0: subtract 1 more
          	LDA 	PROCADDRS
          	SBC 	PC
          	PHA
          	LDA 	PROCADDRS+1
          	SBC 	PC+1
          	BNE 	BRA11
          	PLA
          	CMP 	#$80
          	BCC 	LASTOB1
RANGEER    	JSR 	ERR.1
          	JMP 	LASTOB
;
BRA11     	CMP 	#$FF
          	JMP 	BRA1

BRA     	CMP 	#$80
          	BCC 	RANGEER
LASTOB1    	JMP 	LASTOB
;
; Instructions with more addressing modes, immediate first
;
MOD     	LDX 	#$00
          	JSR 	SRCHMODS
          	BNE 	WHICHMODE
IFPSEU     	JMP 	IFPSEU1
;
WHICHMODE  	JSR 	NXTLETTER
          	LDA 	CRT,Y
          	CMP 	#$23			; '#'
          	BNE 	ACCU1
          	LDX 	#$0B				; mode 11: immediate
          	JSR 	FETCHOP
          	LDX 	#ATLABLH-ATCOND		; #L, or #H, ?
          	JSR 	SRCHAT
          	INY
          	LDA 	CRT,Y
          	CMP 	#$27
          	BNE 	IMMLABEX
          	LDA 	CRT+1,Y
          	JMP 	LASTOB
;
IMMLABEX   	LDX 	#$00
          	JSR 	OPERTST
          	LDA 	PROCADDRS
          	JMP 	LASTOB
;
IMMLABL    	JSR 	OPERTST
          	LDA 	PROCADDRS
          	JSR 	STPROB
          	LDA 	EXT
          	BEQ 	ASGOON6
          	LDA 	#$1F				; directive: low byte
          	BNE 	P3RDIR

IMMLABH    	JSR 	OPERTST
          	LDA 	PROCADDRS+1
          	JSR 	STPROB
          	LDA 	EXT
          	BEQ 	ASGOON6
          	LDA 	#$2F				; directive: high byte
;
; Write relocation directive A in pass 3, nothing in the other passes
;
P3RDIR     	PHA
          	LDA 	PASS
          	BPL 	NOTP3
          	PLA
          	INC 	HEXDEC
          	PHA
          	JSR 	STPROB
          	PLA
          	CMP 	#$2F				;
          	BEQ 	P3LALSO
ASGOON6    	JMP 	ASGOON
;
NOTP3     	PLA
          	JMP 	ASGOON
P3LALSO    	LDA 	PROCADDRS
          	INC 	HEXDEC
          	JMP 	LASTOB
;
; Store the high byte of an address. In pass 3 an external address is followed by $0F
;
EXTP3     	JSR 	STPROB
          	LDA 	EXT
          	BNE 	ASGOON6
          	LDA 	#$0F				; directive: external address
          	JMP 	P3RDIR
;
ACCU       	LDX 	#$0C				; mode 12: accumulator
          	JSR 	FETCHOP
          	JMP 	ASGOON
;
; Find the addressing mode: accumulator, *zero page, (indirect), absolute
;
ACCU1     	LDX 	#MODACCU-COMTABLE	; A followed by a space?
          	JSR 	SRCHCOM
          	TAX
          	LDA 	CRT,Y
          	CMP 	#$2A
          	BNE 	INDIR
          	INY
          	JSR 	GETOPER
          	BEQ 	ZEROPG
          	LDX 	#ATZXY-ATCOND		; ,X or ,Y
          	BNE 	ABSINDX
;
INDIR     	CMP 	#'('
          	BNE 	ABS1
          	INY
          	JSR 	GETOPER
          	LDX 	#MODIND-COMTABLE	; ) followed by a space?
          	JSR 	SRCHCOM
          	LDX 	#ATINDXY-ATCOND		; ,X) or ),Y
          	BNE 	ABSINDX
          	BNE 	ABSINDX				; never reached

ABS1     	JSR 	GETOPER
          	BEQ 	ABS
          	LDX 	#ATAXY-ATCOND		; ,X or ,Y
ABSINDX   	JSR 	SRCHAT
          	TAX
          	JMP 	OPER
;
; Absolute modes, X = mode number after the INX chain (see MNEMMODS)
;
INDABS     	INX
ABSY       	INX
ABSX     	INX
ABS     	INX
          	JSR 	FETCHOP
STPRLOPR   	LDA 	PROCADDRS			; low byte first
          	JSR 	STPROB
          	LDA 	PROCADDRS+1
          	JMP 	EXTP3
;
; Zero page modes, X = mode number after the INX chain (see MNEMMODS)
; Error 0 if the high byte of the operand is not 0
;
INDX       	INX
INDY       	INX
ZEROY      	INX
ZEROX      	INX
ZEROPG     	INX
          	INX
          	INX
          	INX
          	INX
          	JSR 	FETCHOP
          	LDA 	PROCADDRS
          	JSR 	STPROB
          	LDA 	PROCADDRS+1
          	BEQ 	ASGOOND
          	LDX 	#$00
          	LDA 	PASS
          	BEQ 	ASGOOND
          	JSR 	ERR.0				; error 0: not a zero page address
ASGOOND    	JMP 	ASGOON
;
; Store the opcode for mode X of the instruction at PNTR
; Counts the 1 bits before the bit of this mode
;
FETCHOP    	STX 	SCRAT0
          	LDX 	PNTR
          	LDA 	MNEMMODS+1,X
          	STA 	SCRAT0+1
          	LDA 	#$04				; 4 modes in the first byte
          	STA 	SCRAT1
          	LDA 	MNEMMODS,X
NXTA     	DEC 	SCRAT1
          	BMI 	TRYZOPS
          	ASL 	A
          	BCC 	DONTSKA
          	INX
DONTSKA    	DEC 	SCRAT0
          	BNE 	NXTA
          	BCS 	FETCHIT
MODEER     	LDX 	#$00
          	JSR 	ERR.B			;  ;UNIMPLEMENTED ADDR MODE
          	RTS

TRYZOPS    	LDA 	SCRAT0+1
NXTZOP     	ASL 	A
          	BCC 	DONTSKZ
          	INX
DONTSKZ    	DEC 	SCRAT0
          	BNE 	NXTZOP
          	BCC 	MODEER
FETCHIT    	LDA 	MNEMMODS+1,X
;
; Store an object byte.  In: A = byte.  Out: X = 0
; Pass 1: only count.  Pass 2: list it, store it if .OS.  Pass 3: to the buffer
;
STPROB     	PHA
          	LDX 	#$00
          	LDA 	PASS
          	BEQ 	SKIPSTOR
          	BMI 	P3STORE
          	LDA 	TLIST
          	BEQ 	STOBJBYT
          	LDA 	MACEXPAND
          	BEQ 	PROB
          	LDA 	LSTEXPOB
          	BEQ 	STOBJBYT
PROB     	LDA 	LNINDEX
          	BNE 	PROBNL
PR1EOB     	LDA 	#$05
          	STA 	LNINDEX
          	JSR 	PRPC
PROBNL     	LDA 	LNINDEX
          	CMP 	#$0E				; line full: 3 bytes printed
          	BNE 	PROBJBYT
          	JSR 	PRASLIN
          	JSR 	OUTCR
          	JMP 	PR1EOB

PROBJBYT   	JSR 	OUTSP
          	LDA 	LNINDEX
          	CLC
          	ADC 	#$03
          	STA 	LNINDEX
          	PLA
          	PHA
          	JSR 	OUTBYTE
STOBJBYT   	LDA 	OSTORE				; .OS?
          	BEQ 	SKIPSTOR
          	PLA
          	STA 	(REL,X)
INCPCREL   	JSR 	INCPC
          	JSR 	INCREL
          	RTS
;
; Print PC and -
;
PRPC     	LDA 	PC+1
          	JSR 	OUTBYTE
          	LDA 	PC
          	JSR 	OUTBYTE
          	LDA 	#'-'			;
          	JSR 	OUTCHAR
          	RTS

SKIPSTOR    PLA
          	CLV							; V=0: always jump
          	BVC 	INCPCREL
;
; Pass 3: directives (HEXDEC <> 0) do not count for PC
;
P3STORE     PLA
          	JSR 	STINRBUF
          	LDA 	HEXDEC
          	BNE 	RDIRSTRD
          	JSR 	INCPC
          	JMP 	RBUFULL
;
RDIRSTRD   	DEC 	HEXDEC
RBUFULL    	LDA 	RECPOINT
          	CMP 	#$FF				; buffer full?
          	BCS 	PUTRBUFR
          	RTS
;
PUTRBUFR    JSR 	PUTRBUF
;
; New record in the buffer, it starts with the load address
;
RESETRBUF   STX 	RECPOINT
          	LDA 	PC
          	JSR 	STINRBUF
          	LDA 	PC+1
          	JSR 	STINRBUF
          	RTS

ENPASS2    	BEQ 	NOLA
;
; >LABELS: print the label file, number of errors, last PC and REL
;
LABELS     	JSR 	EXLA
NOLA     	JSR 	CLRSPR
          	JSR 	PRERRORS
          	JSR 	PRPCREL
          	JMP 	MONLOOP
;
; Print the error count
;
PRERRORS   	LDA 	ERRORS+1
          	JSR 	OUTBYTE
          	LDA 	ERRORS
          	JMP 	OUTBYTE
;
; Print ,PC,REL
;
PRPCREL    	LDA 	#','
          	JSR 	OUTCHAR
          	LDA 	PC+1
          	JSR 	OUTBYTE
          	LDA 	PC
          	JSR 	OUTBYTE
          	LDA 	#','
          	JSR 	OUTCHAR
          	LDA 	REL+1
          	JSR 	OUTBYTE
          	LDA 	REL
          	JMP 	OUTBYTE
;
; Make the label file empty (STEND0 writes the end mark)
;
SPRESSTST   LDA 	STST
          	STA 	SPRES
          	LDA 	STST+1
          	STA 	SPRES+1
          	RTS
;
; List the source line for an error message, also when the listing is off
;
PRASLNER   	TYA
          	PHA
          	JMP 	PRSUPR
;
; List the source line behind the object code, if it was not listed yet
;
PRASLIN    	TYA
          	PHA
          	LDA 	PASS
          	CMP 	#$01
          	BNE 	ASLNPRNTD
          	LDA 	TLIST
          	BEQ 	ASLNPRNTD
PRSUPR     	LDA 	LN2BOUT
          	BEQ 	ASLNPRNTD
          	LDY 	LNINDEX
          	LDA 	MACEXPAND
          	BNE 	ASLNPRNTD
TO16     	INY
          	JSR 	OUTSP
          	CPY 	#$10
          	BCC 	TO16
          	LDY 	LINELEN
          	JSR 	PRFIRST
          	JSR 	OUTSP
          	JSR 	PRCRT
ASLNPRNTD   STX 	LNINDEX
          	PLA
          	TAY
          	STX 	LN2BOUT
          	RTS
;
; Add the label at CRT,Y to the label file with value PC
; !!!NAME (macro) and ...NAME (label in a macro) get a sequence number in place of
; the 2nd and 3rd character, so the same name can be used again
; Out: C=0 ok, SCRAT0 = label entry.  C=1 error
;
NEWLABEL   	LDA 	SPRES
          	STA 	SAVEM
          	LDA 	SPRES+1
          	STA 	SAVEM+1
          	LDA 	MACEXPAND
          	BEQ 	NLMDEF
          	JSR 	MACDEF
          	BNE 	NLMLAB
          	CLC
          	RTS
;
NLMLAB    	JSR 	MACLAB
          	BNE 	NLNORM
          	JSR 	SETMSEQ
          	JMP 	NLSTSEQ

NLMDEF     	JSR 	MACDEF
          	BNE 	NLNORM
          	JSR 	PRASLIN
          	LDA 	#$00
          	STA 	CRT+1,Y
          	STA 	CRT+2,Y
          	LDA 	MGFLAG
          	BNE 	NLSTSEQ
          	JSR 	SETFSEQ
NLSTSEQ    	STY 	SAVEY
          	JSR 	STLABADR
          	LDX 	SAVEY
          	JSR 	STLABCH
          	JSR 	STLABCH
          	JSR 	STLABCH
          	JMP 	NLSTLAB
;
NLNORM     	STY 	SAVEY
          	JSR 	STLABADR
          	LDX 	SAVEY
NLSTLAB    	LDA 	CRT,X
          	CMP 	#'@'
          	BCC 	NLILLCH
NLCHAR1    	JSR 	STLABCH
          	LDA 	CRT,X
          	CMP 	#$20
          	BEQ 	NLLAST
          	LDA 	MACEXPAND
          	BEQ 	NLNXTCH
          	LDA 	CRT,X
          	CMP 	#')'
          	BEQ 	NLLAST
NLNXTCH    	LDA 	CRT,X
          	JSR 	TSTLABCH
          	BCC 	NLCHAR1
NLILLCH   	JSR 	STEND0
          	LDX 	#$00
          	JSR 	ERR.C				;ILLEGAL CHAR IN LABEL
          	SEC
          	RTS
;
NLLAST     	LDA 	(SPRES),Y
          	ORA 	#$80
          	STA 	(SPRES),Y
          	SEC
          	TYA
          	ADC 	SPRES
          	STA 	SPRES
          	LDX 	#$00
          	TXA
          	ADC 	SPRES+1
          	STA 	SPRES+1
          	CMP 	STEN+1
          	BEQ 	SOVFLW
          	BCS 	SOVFLW1				; 65C02 SOVFLW
;
; Search the new label: if it is not the last one in the file it is a duplicate
;
NLDUP     	JSR 	STEND0
          	LDY 	SAVEY
          	JSR 	EVLABEX
          	LDA 	SCRAT0+1
          	PHA
          	LDA 	SCRAT0
          	PHA
          	JSR 	NXTLABSK
          	JSR 	GETFRSTCH
          	BEQ 	NLOK
          	PLA
          	STA 	SCRAT0
          	PLA
          	STA 	SCRAT0+1
          	JSR 	ERR.6				;DULPLICATE LABEL
          	JMP 	OLDSPRES

NLOK      	PLA
          	STA 	SCRAT0
          	PLA
          	STA 	SCRAT0+1
          	LDY 	SAVEY
          	CLC
          	RTS

SOVFLW     	LDA 	SPRES
          	CMP 	STEN
          	BCC 	NLDUP
SOVFLW1    	JSR 	ERR.E
OLDSPRES   	LDA 	SAVEM
          	STA 	SPRES
          	LDA 	SAVEM+1
          	STA 	SPRES+1
          	JSR 	STEND0
          	LDY 	SAVEY
          	SEC
          	RTS
;
; Write the end mark of the label file at SPRES+2
;
STEND0     	LDA 	#$00
          	LDY 	#$02
          	STA 	(SPRES),Y
          	RTS
;
; Z=1 if there is !!! at CRT,Y
;
MACDEF     	LDA 	CRT,Y
          	CMP 	#'!'
MACCMP23   	BNE 	RETM
          	CMP 	CRT+1,Y
          	BNE 	RETM
          	CMP 	CRT+2,Y

RETM      	RTS
;
; Z=1 if there is ... at CRT,Y
;
MACLAB     	LDA 	CRT,Y
          	CMP 	#$2E
          	JMP 	MACCMP23
;
; Put the file sequence number behind the !
;
SETFSEQ    	LDA 	FILESEQ
          	STA 	CRT+1,Y
          	LDA 	FILESEQ+1
          	STA 	CRT+2,Y
          	RTS
;
; Put the macro sequence number behind the .
;
SETMSEQ     LDA 	MACSEQ
          	STA 	CRT+1,Y
          	LDA 	MACSEQ+1
          	STA 	CRT+2,Y
          	RTS
;
; Store PC as value of the new label
;
STLABADR  	LDY 	#$00
          	LDA 	PC
          	STA 	(SPRES),Y
          	LDA 	PC+1
          	INY
          	STA 	(SPRES),Y
          	RTS
;
; Store the next character of the new label
;
STLABCH    	LDA 	CRT,X
          	INY
          	STA 	(SPRES),Y
          	INX
          	RTS
;
; SCRAT0 = next label. Skips the sequence number, it can have bit 7 set
;
NXTLABSK   	LDY 	#$02
          	LDA 	(SCRAT0),Y
          	CMP 	#'.'
          	BEQ 	SKIPSEQ
          	CMP 	#'!'
          	BNE 	NOSEQ
SKIPSEQ    	JSR 	INCSCR0
          	JSR 	INCSCR0
          	JSR 	INCSCR0
NOSEQ      	JSR 	NXTLILA
          	RTS
;
; Evaluate an expression: terms with + and -
; In : Y = index in CRT
; Out: PROCADDRS = value, ADDPAD = number of undefined labels, EXT = number of
;      internal labels.  Z=1 if a space follows, A = character that follows
;
GETOPER    	STX 	EXT
          	CPY 	#$50
          	BCC 	GETOPRDO
          	JSR 	ERR.A
          	RTS
;
GETOPRDO   	STX 	PROCADDRS
          	STX 	PROCADDRS+1
          	STX 	ADDPAD
          	JMP 	ADDGET
;
GOTIT     	LDA 	CRT,Y
          	CMP 	#'+'
          	BEQ 	ADD
          	CMP 	#'-'
          	BEQ 	SUBTR
          	CMP 	#$20
          	RTS
;
ADD     	INY
ADDGET     	JSR 	EVLABEX
          	BCS 	ADDDO
          	INC 	ADDPAD
ADDDO    	CLC
          	LDA 	ADDRS
          	ADC 	PROCADDRS
          	STA 	PROCADDRS
          	LDA 	ADDRS+1
          	ADC 	PROCADDRS+1
          	STA 	PROCADDRS+1
          	JMP 	GOTIT
;
SUBTR     	INY
          	JSR 	EVLABEX
          	BCS 	SUBTRDO
          	INC 	 ADDPAD
SUBTRDO    	SEC
          	LDA 	PROCADDRS
          	SBC 	ADDRS
          	STA 	PROCADDRS
          	LDA 	PROCADDRS+1
          	SBC 	ADDRS+1
          	STA 	PROCADDRS+1
          	JMP 	GOTIT
;
; Evaluate one term: %binary, decimal, $hex, = (PC) or a label
; In : Y = index in CRT
; Out: C=1 ADDRS = value, Y = index after the term.  C=0 label undefined
;      SYMBOLIC <> 0 if it is a label, SCRAT0 = label entry
;
EVLABEX    	JSR 	SR0STST
          	STX 	SYMBOLIC
          	STY 	SCRAT3
          	STX 	ADDRS
          	STX 	ADDRS+1
          	LDA 	CRT,Y
          	CMP 	#'%'
          	BNE 	EVTSTDEC
EVBINEX     INY
          	LDA 	CRT,Y
          	CMP 	#'0'
          	BEQ 	EVBIN0
          	CMP 	#'1'
          	BEQ 	EVBIN1
          	SEC
          	RTS
;
EVBIN0     	CLC
          	BCC 	EVBININ

EVBIN1     	SEC
EVBININ    	ROL 	ADDRS
          	ROL 	ADDRS+1
          	JMP 	EVBINEX
;
EVTSTDEC   	JSR 	EVDEC
          	BCS 	EVDECEX
          	LDA 	CRT,Y
          	JMP 	EVTSTHX
;
; Decimal: go to the last digit, then add from right to left
;
EVDECEX    	INY
          	LDA 	CRT,Y
          	JSR 	EVDEC
          	BCS 	EVDECEX
          	TYA
          	PHA
EVDECCNT   	DEY
          	LDA 	CRT,Y
          	STY 	SAVE
          	JSR 	EVDEC
          	BCC 	EVDECOK
          	BEQ 	EVDECNXT
          	TAY
EVDECCONV  	LDA 	DECTABL,X
          	CLC
          	ADC 	ADDRS
          	STA 	ADDRS
          	LDA 	DECTABH,X
          	ADC 	ADDRS+1
          	STA 	ADDRS+1
          	DEY
          	BNE 	EVDECCONV
EVDECNXT   	LDY 	SAVE
          	INX
          	CPX 	#$05
          	BNE 	EVDECCNT
EVDECOK    	PLA
          	TAY
          	LDX 	#$00
          	SEC
          	RTS
;
DECTABL		.BYTE $01, $0A, $64, $E8, $10
DECTABH		.BYTE $00, $00, $00, $03, $27
;
; C=1 and A = value if A is a decimal digit
;
EVDEC     	CMP 	#'0'
          	BCC 	EVNODEC
          	CMP 	#':'
          	BCC 	DECIM
EVNODEC     CLC
          	RTS
;
DECIM     	AND 	#$0F
          	SEC
          	RTS

EVTSTHX    	CMP 	#'$'
          	BEQ 	EVHEXEX
          	CMP 	#'='
          	BEQ 	EVPC
;
; Search a label in the label file
;
EVSYM   	LDX 	SCRAT3
          	LDY 	#$02
          	LDA 	(SCRAT0),Y
          	CMP 	#'/'
          	BNE 	EVTABEND1
          	INY
EVTABEND1  	LDA 	(SCRAT0),Y
          	BEQ 	EVTABEND
          	JMP 	EVMSEQ
;
; Not found: skip the name, error 8 except in pass 1
;
EVTABEND   	LDX 	#$00
          	LDY 	SCRAT3
EVSKLAB	   	INY
          	LDA 	CRT,Y
          	JSR 	TSTLABCH
          	BCC 	EVSKLAB
          	CMP 	#'!'
          	BEQ 	EVNEST
          	CMP 	#'.'
          	BNE 	EVTSTP2
EVNEST     	LDA 	MACSRCH
          	BNE 	EVSKLAB
          	LDA 	MACEXPAND
          	BNE 	EVSKLAB
EVTSTP2    	LDA 	PASS
          	BEQ 	EVNOTOK
          	JSR 	ERR.8				 ;UNDEFINED LABEL
EVNOTOK    	CLC
          	RTS
;
EVPC     	LDA 	PC
          	STA 	ADDRS
          	LDA 	PC+1
          	STA 	ADDRS+1
          	INY
          	SEC
          	RTS
;
EVHEXEX    	LDX 	#ADDRS-TXST
          	INY
          	JSR 	PARM
          	LDA 	SCRAT2
          	BNE 	EVOK
          	JSR 	ERR.D
          	CLC
          	RTS
;
; Compare the name with a label file entry
;
EVCOMP     	LDA 	(SCRAT0),Y
          	PHP
          	AND 	#$7F
          	CMP 	CRT,X
          	BNE 	EVNOMATCH
          	INX
          	INY
          	PLP
          	BPL 	EVCOMP
          	TXA
          	TAY
          	LDA 	CRT,Y
          	JSR 	TSTLABCH
          	BCS 	EVSYMEQ
          	BCC 	EVTONXT
;
EVNOMATCH   PLP
EVTONXT     LDX 	#$00
          	JSR 	NXTLABSK
          	CLV
          	BVC 	EVSYM
;
; Label found
;
EVSYMEQ    	TYA
          	TAX
          	LDY 	#$00
          	LDA 	(SCRAT0),Y
          	STA 	ADDRS
          	INY
          	LDA 	(SCRAT0),Y
          	STA 	ADDRS+1
          	INY
          	LDA 	(SCRAT0),Y
          	CMP 	#'/'
          	BEQ 	EVEXT
          	INC 	EXT
EVEXT     	TXA
          	TAY
          	LDX 	#$00
          	INC 	SYMBOLIC
EVOK     	SEC
          	RTS
;
; Evaluate the operand, error A if it is not followed by a space
;
OPERTST    	JSR 	GETOPER
          	BNE 	OPER1
          	RTS

OPER1     	JSR 	ERR.A				;ERR IN OR NO OPERAND
          	RTS
;
; C=0 if A is allowed in a label
;
TSTLABCH   	CMP 	#'.'
          	BCC 	BADLACHA
          	CMP 	#'='
          	BEQ 	BADLACHA
          	CMP 	#'{'
          	BCC 	LABCHAOK
BADLACHA   	SEC
LABCHAOK   	RTS
;
; Print the label file in 3 columns, without the labels of macros
;
EXLA     	LDY 	#MESLABS-MESERROR
          	JSR 	MESSAGE
          	JSR 	SR0STST
LAPRALL    	STX 	DC
          	JSR 	OUTCR
LAEND     	LDY 	#$02
          	LDA 	(SCRAT0),Y
          	BNE 	LANORM
          	JSR 	OUTCR
          	RTS
;
LANORM     	JSR 	CRTTXTLIN
          	LDA 	CRT
          	CMP 	#'!'
          	BEQ 	LANXT
          	CMP 	#'.'
          	BNE 	LAPRONE
LANXT     	JSR 	NXTLABSK
          	JMP 	LAEND

LAPRONE    	TYA
          	CLC
          	ADC 	DC
          	STA 	DC
          	JSR 	PRCRT
          	LDA 	#'='
          	JSR 	OUTCHAR
          	JSR 	PRFIRST
          	JSR 	NXTLABSK
          	LDY 	DC
LACOL     	LDY 	DC
          	JSR 	OUTSP
          	INY
          	STY 	DC
          	CPY 	#$12				; next column?
          	BEQ 	LAEND
          	CPY 	#$24
          	BEQ 	LAEND
          	BCS 	LAPRALL				; 3 columns: new line
          	BNE 	LACOL
;
; >PASS: do pass 2 by hand, after a source from tape
;
PASS1      	STX 	HEXDEC
          	JMP 	EXPASS2
;
; Labels in a macro and macro names only match when the sequence number is the same
;
EVMSEQ     	LDA 	(SCRAT0),Y
          	CMP 	#'.'
          	BNE 	EVFSEQ1
          	LDA 	MACEXPAND
          	BEQ 	EVTONXT1
          	INY
          	LDA 	(SCRAT0),Y
          	CMP 	MACSEQ
          	BNE 	EVTONXT1
          	INY
          	LDA 	(SCRAT0),Y
          	CMP 	MACSEQ+1
          	BNE 	EVTONXT1
          	LDA 	CRT,X
          	CMP 	#'.'
          	BNE 	EVTONXT1
          	BEQ 	EVMACSRCH
EVFSEQ1    	CMP 	#'!'
          	BNE 	EVMSRCH
          	INY
          	LDA 	(SCRAT0),Y
          	BNE 	EVFSEQ
          	INY
          	LDA 	(SCRAT0),Y
          	BEQ 	EVFSEQOK
          	DEY
          	LDA 	(SCRAT0),Y
EVFSEQ    	CMP 	FILESEQ
          	BNE 	EVTONXT1
          	INY
          	LDA 	(SCRAT0),Y
          	CMP 	FILESEQ+1
          	BNE 	EVTONXT1
EVFSEQOK   	LDA 	MACSRCH
          	BEQ 	EVMACSRCH
          	BNE 	EVMACDEF
EVMSRCH    	LDA 	MACSRCH
          	BNE 	EVTONXT1
          	LDA 	CRT,X
          	CMP 	#'.'
          	BEQ 	EVTONXT1
          	CMP 	#'!'
          	BNE 	EVCOMP1
EVTONXT1   	JMP 	EVTONXT
;
EVMACSRCH   INX
          	INX
          	INX
EVMACDEF   	INY
EVCOMP1   	JMP 	EVCOMP
;
; Tape 0 1 device off KIM-1
;
; Tape motors: deck 0 = record, deck 1 = play. Bit 1 = motor on
;
TD0OFF     	LDA 	CPORT
          	AND 	#$FE
          	STA 	CPORT
          	RTS
;
TD1OFF     	LDA 	CPORT
          	AND 	#$FD
          	STA 	CPORT
          	RTS
;
; Tape device 0 1 on KIM-1
;
TD0ON     	LDA 	CPORT
          	ORA 	#$01
          	STA 	CPORT
          	RTS
;
TD1ON     	LDA 	CPORT
          	ORA 	#$02
          	STA 	CPORT
          	RTS
;
; >OFF n: tape motor off
;
OFF        	LDX 	#FIRST-TXST
          	JSR 	GETDECPARM
          	LDA 	FIRST
          	BNE 	TSTTD1
          	JSR 	TD0OFF
          	JMP 	MONLOOP1
;
TSTTD1     	CMP 	#$01
          	BEQ 	TD1OFF1
ERR161     	JMP 	ERR.16
;
TD1OFF1    	JSR 	TD1OFF
          	JMP 	MONLOOP1
;
; >ON n: tape motor on
;
ON         	LDX 	#FIRST-TXST
          	JSR 	GETDECPARM
          	LDA 	FIRST
          	BNE 	TSTTD11
          	JSR 	TD0ON
          	JMP 	MONLOOP1
;
TSTTD11    	CMP 	#$01
          	BNE 	ERR161				;ILLEGAL TAPEDECK NR
          	JSR 	TD1ON
          	JMP 	MONLOOP1
;
; Wait 8, 4, 2 or 1 times 0.37 second (at 1 MHz)
;
DELAY8T    	JSR 	DELAY4T
DELAY4T    	JSR 	DELAY2T
DELAY2T    	JSR 	DELAYT
DELAYT    	LDX 	#$60				; 160 times 256 loops
          	STX 	DELAY1
          	STX 	DELAY2
DELAYON    	INC 	DELAY1
          	BNE 	DELAYON
          	INC 	DELAY2
          	BNE 	DELAYON
          	LDX 	#$00
          	RTS
;
; Motor 1 on and wait
;
TD1ONW     	JSR 	TD1ON
          	JSR 	DELAYT
          	RTS
;
; Motor 0 on and wait 3 seconds, for the leader
;
TD0ONW     	JSR 	TD0ON
          	JSR 	DELAY8T
          	RTS
;
TD1OFW      	JSR 	DELAYT
          	JSR 	TD1OFF
          	RTS
;
TD0OFW     	JSR 	DELAYT
          	JSR 	TD0OFF
          	RTS
;
; Print character A on terminal, and on the printer if >HARD SET.  Keeps X and Y
;
OUTCHAR    	PHA
          	STY 	SAVEY
          	STX 	SAVEX
          	LDA 	PRINTCTL
          	BEQ 	NOHARDCP
          	PLA
HALAYOUT1  	PHA
          	JSR 	HALAYOUT
NOHARDCP   	PLA
          	JSR 	PRBRKTST
          	LDY 	SAVEY
          	LDX 	SAVEX
          	CLD
          	RTS
;
; Read a character, handles the control keys.  Keeps X and Y
;
INSAVXY    	STY 	SAVEY
          	STX 	SAVEX
          	JSR 	INTSTCHR
          	LDY 	SAVEY
          	LDX 	SAVEX
          	CLD
          	RTS
;
; New line. Room for a line feed in the NOPs, here PRINT does the line feed
;
OUTCR     	JSR 	JSROUTCR1
          	NOP
          	NOP
          	NOP
          	NOP
          	NOP
          	RTS
;
JSROUTCR1  	LDA 	#$0D
          	JSR 	OUTCHAR
          	RTS
;
OUT2SP     	JSR 	OUTSP
OUTSP     	LDA 	#' '
          	JSR 	OUTCHAR
          	RTS
;
; Print A as 2 hex digits
;
OUTBYTE     PHA
          	LSR 	A
          	LSR 	A
          	LSR 	A
          	LSR 	A
          	JSR 	OUTNIBBLE
          	PLA
          	JSR 	OUTNIBBLE
          	RTS
;
OUTNIBBLE  	AND 	#$0F
          	ORA 	#$30
          	CMP 	#':'
          	BCC 	NODEC
          	ADC 	#$06				; C=1: adds 7
NODEC     	JSR 	OUTCHAR
          	RTS
;
; >NUMBER x y: renumber from line x with increment y. The first line gets x + y
;
NUMBER     	JSR 	EXNUMB
          	JMP 	MONLOOP

EXNUMB    	JSR 	INFL
          	LDA 	LAST+1
          	CMP 	#$FF
          	BNE 	RENUMB
          	JMP 	ERR.11				; MISSING PARM IN NU COMM
;
; Renumber from SCRAT0 to the end.  In: FIRST, LAST = increment
;
RENUMB     	LDY 	#$00
          	CLC
          	SED
RENULN     	PHP
          	CPY 	#$02
          	BNE 	RENUADD
          	JSR 	NXTLILA
          	PLP
          	BCC 	RENUMBD
          	JMP 	ERR.10				;LINE # OVRFLW

RENUMBD    	LDA 	(SCRAT0),Y
          	BNE 	RENUMB
          	CLD
          	RTS
;
RENUADD    	PLP
          	LDA 	LAST,Y
          	ADC 	FIRST,Y
          	STA 	FIRST,Y
          	STA 	(SCRAT0),Y
          	INY
          	BNE 	RENULN
;
; .RC: relocator off
;
RC         	LDA 	#$6F				; directive: relocator off
          	JMP 	P3RDIR
;
; Get a line number and find that line
;
GPLNGE      	LDX 	#FIRST-TXST
          	JSR 	GETDECPARM
PXFEOF     	STY 	SAVE
          	JSR 	FINDLNGE
          	LDY 	SAVE
          	RTS
;
; >GET Fx y: read files from tape 1 or disk until file x is loaded or the end mark is found
;
GET     	JSR 	GPARMS
GGOTIT     	LDA 	HFILENO
          	CMP 	#$EE				; end mark?
          	BEQ 	GEOF
          	LDA 	LOADNO
          	BEQ 	GTRYAGN
          	JMP 	MONLOOP

GTRYAGN    	JSR 	GHFILE
          	JMP 	GGOTIT

GEOF     	JSR 	TXTEND0
          	JMP 	MONLOOP
;
; Where to load: after clearing the text, at the end (APPEND) or at line y
;
GPARMS    	JSR 	GETFILNO
          	JSR 	GETCRTUP
          	CMP 	#' '
          	BNE 	GAPP
GCLEAR      	JSR 	TXTCLEAR
          	CLC
          	BCC 	GSA
;
GAPP     	CMP 	#'A'
          	BNE 	GSRCHSA
GSA     	LDA 	TPRES
          	STA 	SCRAT0
          	LDA 	TPRES+1
          	STA 	SCRAT0+1
          	CLC
          	BCC 	GHFILE
;
GSRCHSA    	JSR 	GPLNGE
;
; Read one file at SCRAT0: first the header, then the data
; The data is read but not stored if it is not the file we want
;
GHFILE    	JSR 	TD1ONW
          	JSR 	TADSHFADS
          	STA 	LOADNO
          	JSR 	LOADER
          	BNE 	GLOADERR
          	LDA 	SCRAT0
          	STA 	TSTART
          	LDA 	SCRAT0+1
          	STA 	TSTART+1
          	SEC
          	LDA 	HEND
          	SBC 	HSTART
          	PHA
          	LDA 	HEND+1
          	SBC 	HSTART+1
          	TAX
          	PLA
          	STA 	PROCADDRS
          	CLC
          	ADC 	SCRAT0
          	STA 	TEND
          	TXA
          	STA 	PROCADDRS+1
          	ADC 	SCRAT0+1
          	STA 	TEND+1
          	LDA 	#$00
          	STA 	LOADNO
          	LDA 	FILENO
          	BEQ 	GDOLOAD
          	CMP 	HFILENO
          	BNE 	GAFILE
GDOLOAD   	INC 	LOADNO
          	LDA 	TEND+1
          	CMP 	TXEN+1
          	BCC 	GAFILE
          	BNE 	GTXTOVFLW
          	LDA 	TEND
          	CMP 	TXEN
          	BCC 	GAFILE
GTXTOVFLW  	LDA 	#$01
          	STA 	TERM
          	LDX 	#$00
          	JMP 	ERR.F				;TEXT FILE OVRFLW
;
GAFILE     	JSR 	LOADER
          	BNE 	GLOADERR
          	LDX 	#$00
          	JSR 	GLOADED
          	JSR 	TD1OFW
          	JSR 	PRFILINFO
          	RTS

GLOADERR   	LDX 	#$00
          	LDA 	LOADNO
          	BEQ 	GNTFATAL
          	STA 	TERM
GNTFATAL    	JSR 	TXTEND0
          	JSR 	ERR.17
          	RTS
;
; TSTART, TEND = address of the file header.  Out: A = 1
;
TADSHFADS  	LDA 	#HFILENO &$FF
          	STA 	TSTART
          	LDA 	#HEND+2 &$FF
          	STA 	TEND
          	LDA 	#$01
          	STA 	TSTART+1
          	STA 	TEND+1
          	RTS
;
; >PUT Fw x y: write text to tape 0 or disk.  PUT X writes an end mark ($EE)
;
PUT        	JSR 	HFLTXTADS
          	JSR 	GETCRTUP
          	CMP 	#$20
          	BEQ 	PUTITRETM
          	CMP 	#'X'
          	BNE 	PFILNO
          	LDA 	#$EE				; end mark
          	STA 	FILENO
          	STA 	FIRST+1
          	JSR 	PXFEOF
          	INY
          	BNE 	PSA
PFILNO     	JSR 	GETFILNO
          	CPY 	#$50
          	BCS 	PUTITRETM
          	JSR 	GPLNGE
PSA      	LDA 	SCRAT0
          	STA 	HSTART
          	LDA 	SCRAT0+1
          	STA 	HSTART+1
          	JSR 	NXTLETTER
          	LDX 	#FIRST-TXST
          	JSR 	GETDECPARM
          	LDY 	#$02
          	LDA 	(SCRAT0),Y			; end of text?
          	BEQ 	PEA
          	JSR 	LNNRLESS
          	BCS 	PEA
          	BPL 	PEA
          	JSR 	NXTLILA
PEA     	LDA 	SCRAT0
          	STA 	HEND
          	LDA 	SCRAT0+1
          	STA 	HEND+1
PUTITRETM   JSR 	PUTIT
          	JMP 	MONLOOP
;
; Write header and data
;
PUTHF      	JSR 	TADSHFADS
          	LDA 	FILENO
          	STA 	HFILENO
          	JSR 	PUTH
          	LDY 	#$03
PUTF     	LDA 	HSTART,Y
          	STA 	TSTART ,Y
          	DEY
          	BPL 	PUTF
PUTH      	JSR 	SAVER
          	RTS
;
; File loaded: set the new end of the text file
;
GLOADED    	LDA 	LOADNO
          	BEQ 	GRET
          	LDA 	TEND
          	STA 	TPRES
          	LDA 	TEND+1
          	STA 	TPRES+1
          	JSR 	TXTEND0
GRET     	RTS
;
; Print file number, length and addresses of the file
;
PRFILINFO  	LDA 	#'F'
          	JSR 	OUTCHAR
          	LDA 	HFILENO
          	JSR 	OUTBYTE
          	JSR 	OUT2SP
          	LDA 	PROCADDRS+1
          	JSR 	OUTBYTE
          	LDA 	PROCADDRS
          	JSR 	OUTBYTE
          	LDA 	LOADNO
          	BEQ 	PRNOADRS
          	JSR 	OUT2SP
          	LDA 	TSTART+1
          	JSR 	OUTBYTE
          	LDA 	TSTART
          	JSR 	OUTBYTE
          	LDA 	#$2D
          	JSR 	OUTCHAR
          	LDA 	TEND+1
          	JSR 	OUTBYTE
          	LDA 	TEND
          	JSR 	OUTBYTE
PRNOADRS   	JSR 	OUTCR
          	RTS
;
; Copy the default memory areas.  In: X = 0
;
SETBNDS    	LDA 	DEFAULTS,X
          	STA 	TXST,X
          	INX
          	CPX 	#$08
          	BCC 	SETBNDS
          	LDA 	DEFAULTS+8
          	STA 	PURECL
          	LDA 	DEFAULTS+9
          	STA 	PURECH
          	LDX 	#$00
CLRTXTST   	JSR 	TXTCLEAR
          	JSR 	SPRESSTST
          	JSR 	STEND0
          	RTS
;
; Default memory areas. The program uses up to 3 bytes after the end addresses
;
DEFAULTS  	.WORD 	$4163			; Workspace defaults, text file start
			.WORD 	$53FC				; text file end
			.WORD 	$5400				; label file start
			.WORD 	$5EFC				; label file end
			.WORD	$5F00				; relocatable buffer
;
; >FIND /s1/ x y: as EDIT, but only print the lines
;
FIND      	STY 	EDITFINDC
          	JMP 	EDSTRING
;
; >EDIT n                 edit one line
; >EDIT /s1/s2/ %c * x y  replace s1 by s2
;   %c  c is the don't care character (default %)
;   *   ask for each one: A alter, D delete line, M move on, S skip line,
;       X exit, ^F edit the line
;   #   do not print the lines
;
EDIT       	STX 	EDITFINDC
          	STX 	SCRAT1
          	JSR 	GETCRTHX
          	BEQ 	EDSTRING
          	LDA 	SCRAT1
          	BNE 	EDSTRING
          	JMP 	EDLINE
;
EDSYNER    	LDX 	#$00
          	JMP 	ERR.15			; syntax error in ED command
;
; Copy the strings to CRTEX, at the same index as in CRT. In use:
;   CRTEX+2 start of s1    CRTEX+1 start of s2    CRTEX+3 0, 1 = *, $FF = #
;   CRTEX-1 column after the string found         CRTEX-2 character to find (^F)
;
EDSTRING   	LDA 	#'%'
          	STA 	DC
          	STX 	ERRORS
          	STX 	ERRORS+1
          	INC 	TABSN
          	LDX 	#$02
          	LDA 	CRT,Y
          	STA 	DELIM
          	INY							; string starts after the delimiter
          	TYA
          	STA 	CRTEX,X
EDSAVSTRS  	CPX 	#$01
          	BNE 	EFSAVSTR
          	LDA 	EDITFINDC
          	BNE 	EFEMPTY
EFSAVSTR   	LDA 	CRT,Y
          	STA 	CRTEX,Y
          	INY
          	CPY 	#$4C				; no closing delimiter
          	BCS 	EDSYNER
          	CMP 	DELIM
          	BNE 	EDSAVSTRS
          	TYA
          	DEX
          	STA 	CRTEX,X
          	BNE 	EDSAVSTRS
EFEMPTY    	LDA 	CRTEX+1
          	CLC
          	SBC 	CRTEX+2
          	BEQ 	EDSYNER
          	LDX 	#$00
          	STX 	CRTEX+3
          	JSR 	NXTLETTER
          	LDA 	CRT,Y
          	CMP 	#'%'
          	BNE 	EDSUBCS
          	INY
          	LDA 	CRT,Y
          	STA 	DC
          	INY
          	JSR 	NXTLETTER
          	LDA 	CRT,Y
EDSUBCS    	CMP 	#'*'
          	BNE 	EFSUPPRO
          	INC 	CRTEX+3
          	BNE 	EFTOPARMS
;
EFSUPPRO    CMP 	#'#'
          	BNE 	EFGTPARMS
          	DEC 	CRTEX+3
EFTOPARMS  	JSR 	NXTWORD
EFGTPARMS   JSR 	INFL
EFEOF     	LDY 	#$02
          	LDA 	(SCRAT0),Y
          	BNE 	EFSRCHSTR
          	JMP 	EDDONE
;
; Search one line. ADDRS = column where the comparison starts
;
EFSRCHSTR   JSR 	EFCT
          	STX 	ADDRS
EFSRCHA1    LDX 	CRTEX+2
          	LDY 	ADDRS
EFEOL     	CPY 	SAVE
          	BEQ 	EFDCDLM
          	BCS 	EFNEWLN
EFDCDLM    	LDA 	CRTEX,X
          	CMP 	DC
          	BEQ 	EFMATCH
          	CMP 	DELIM
          	BNE 	EFCMPCH
          	LDX 	#$00
          	STY 	CRTEX-1
          	BEQ 	EFFOUND
;
EFCMPCH    	CMP 	CRT,Y
          	BEQ 	EFMATCH
EFSRCHON   	INC 	ADDRS
          	BNE 	EFSRCHA1
;
EFMATCH    	INX
          	INY
          	BNE 	EFEOL

EFNEWLN    	LDX 	#$00
EFNXTLN     	JSR 	NXTLILA
          	LDY 	#$02
EFDONE     	DEY
          	BMI 	EFEOF1
          	LDA 	LAST,Y
          	CMP 	(SCRAT0),Y
          	BEQ 	EFDONE
          	BCC 	EDDONE
EFEOF1     	JMP 	EFEOF
;
; String found: count it, print it, ask or change
;
EFFOUND    	JSR 	INCERRORS
          	LDA 	EDITFINDC
          	BNE 	EFPRCOLNR
          	LDA 	CRTEX+3
          	BMI 	EDCHNGE
          	BEQ 	EDCHNGE
EFPRCOLNR  	LDA 	CRTEX+3
          	BMI 	EDSUBCIN
          	JSR 	OUTSP
          	LDA 	ADDRS
          	JSR 	OUTBYTE
          	JSR 	EFPRLIN
EDCR     	JSR 	OUTCR
EDSUBCIN   	LDA 	EDITFINDC
          	BNE 	EFSRCHON
          	LDA 	#'*'
          	JSR 	OUTCHAR
          	JSR 	INSAVXY
          	JSR 	UPPERCASE
          	PHA
          	JSR 	OUTCR
          	PLA
          	CMP 	#'S'
          	BEQ 	EFNEWLN
          	CMP 	#'X'
          	BNE 	EDMAF
EDDONE     	JSR 	CLRSPR
          	JSR 	PRERRORS
          	JMP 	MONLOOP1
;
EDMAF     	CMP 	#'M'
          	BEQ 	EFSRCHON
          	CMP 	#'A'
          	BEQ 	EDCHNGE
          	CMP 	#$06				; ^F
          	BNE 	EDD
          	JSR 	ELSTART
          	JSR 	OUTCR
          	JMP 	EFNEWLN
;
EDD     	CMP 	#'D'
          	BNE 	EDCR
          	JSR 	FILNDEL
          	JMP 	EFNXTLN
;
EDCHNGE   	LDA 	EDITFINDC
          	BEQ 	EDCHNGE1
          	JMP 	EFSRCHON
;
; Replace the string: delete s1, insert s2, store the line
;
EDCHNGE1   	LDA 	CRTEX-1
          	TAY
          	SEC
          	SBC 	ADDRS
          	TAX
EDDELSTR   	JSR 	EDDELCH
          	DEX
          	BNE 	EDDELSTR
          	LDX 	CRTEX+1
EDINSSTR   	LDA 	CRTEX,X
          	CMP 	DELIM
          	BEQ 	EDLINOK
          	JSR 	EDINSCH
          	INY
          	INX
          	BNE 	EDINSSTR
EDLINOK    	STY 	ADDRS
          	JSR 	EDCHNGELN
          	BCS 	EDPRNEW
          	JMP 	EFEOF1
;
EDPRNEW    	LDA 	CRTEX+3
          	BPL 	EDPRNEW1
          	LDA 	#$00
          	JSR 	OUTCHAR
          	JMP 	EFSRCHA1

EDPRNEW1   	JSR 	EFPRLIN
          	JSR 	OUTCR
          	JMP 	EFSRCHA1
;
; Copy the line at SCRAT0 to CRT, not formatted.  Out: SAVE = length
;
EFCT      	LDA 	FORMAT
          	PHA
          	STX 	FORMAT
          	JSR 	CRTTXTLIN
          	PLA
          	STA 	FORMAT
          	INY
          	STY 	SAVE
          	RTS
;
; Add 1 to the BCD counter ERRORS
;
INCERRORS  	SED
          	CLC
          	LDA 	ERRORS
          	ADC 	#$01
          	STA 	ERRORS
          	LDA 	ERRORS+1
          	ADC 	#$00
          	STA 	ERRORS+1
          	CLD
          	RTS
;
; >EDIT n
;
EDLINE     	JSR 	INFL
          	BPL 	MONLOOP13
          	BCS 	MONLOOP13
          	JSR 	EFCT
          	JSR 	PRCRT
          	JSR 	OUTCR
          	JSR 	ELSTART
MONLOOP13   JMP 	MONLOOP1
;
; Line editor. Each key prints or inserts a character
;   ^F c  go to character c      ^H or rubout  delete character
;   CR    ready, keep the rest   ^D            ready, delete the rest
;
ELSTART    	LDY 	#$00
ELF     	JSR 	INSAVXY
          	CMP 	#$06				; ^F
          	BNE 	ELDEL1
          	LDA 	#'>'
          	JSR 	OUTCHAR
          	JSR 	INSAVXY
          	CMP 	#$06				; ^F
          	BEQ 	ELF
          	STA 	CRTEX-2
ELNXTCH    	INY
          	CPY 	SAVE
          	BCC 	ELPRCH
          	BEQ 	ELPRCH
          	RTS
;
ELPRCH     	LDA 	CRT-1,Y
          	PHA
          	JSR 	OUTCHAR
          	PLA
          	CMP 	CRTEX-2
          	BNE 	ELNXTCH
          	BEQ 	ELF
;
ELDEL1     	CMP 	#$08				; BS?
          	BEQ 	ELDEL
          	CMP 	#$7F				; rubout?
          	BNE 	ELCR1
          	LDA 	#$5C
          	JSR 	OUTCHAR
ELDEL     	JSR 	EDDELCH
          	JMP 	ELF

ELCR1     	CMP 	#$0D				; CR?
          	BNE 	ELD
          	JSR 	EDCHNGELN
EL.DONE    	BCC 	ELRET
          	JSR 	OUTCR
EFPRLIN    	JSR 	OUTSP
          	JSR 	PRSPFRST
          	JSR 	OUT2SP
          	LDY 	SAVE
          	JSR 	PRCRT
ELRET     	RTS
;
ELD     	CMP 	#$04				; ^D
          	BNE 	ELINSERT
          	JSR 	OUTCR
          	DEY
          	STY 	SAVE
          	INY
          	JSR 	EDMAX80
          	JMP 	EL.DONE
;
ELINSERT   	JSR 	EDINSCH
          	INY
          	JMP 	ELF
;
; Insert A in CRT at Y
;
EDINSCH    	PHA
          	STY 	ADDRS+1
          	LDY 	SAVE
EDUPW     	LDA 	CRT,Y
          	STA 	CRT+1,Y
          	DEY
          	BMI 	ED76
          	CPY 	ADDRS+1
          	BCS 	EDUPW
ED76     	PLA
          	INY
          	STA 	CRT,Y
          	CPY 	#76
          	BCC 	EDINCEOL
          	DEY
EDINCEOL   	INC 	SAVE
          	LDA 	SAVE
          	CMP 	#76
          	BCC 	EDIRET
          	DEC 	SAVE
EDIRET     	RTS
;
; Delete the character before Y in CRT
;
EDDELCH    	DEY
          	BPL 	EDSVCUR
          	INY
EDSVCUR    	TYA
          	PHA
EDDOWNW    	INY
          	LDA 	CRT,Y
          	STA 	CRT-1,Y
          	CPY 	SAVE
          	BCC 	EDDOWNW
          	DEC 	SAVE
          	BPL 	EDGTCUR
          	INC 	SAVE
EDGTCUR    	PLA
          	TAY
          	RTS
;
; Replace line FIRST by the text in CRT.  C=0 if the line is now empty
;
EDCHNGELN  	LDY 	SAVE
EDMAX80    	INY
          	CPY 	#82
          	BCC 	EDTOTXT
          	LDY 	#81
EDTOTXT    	STY 	 ADDPAD
          	LDX 	#$00
          	JSR 	FILNDEL
          	LDY 	ADDPAD
          	CPY 	#$02
          	BCC 	EDCRET
          	LDY 	#$00
          	JSR 	INSRTLN
          	SEC
EDCRET      RTS
;
; Printer, 66 lines on a page with margins and page number.  In: A = character
; Put JSR to your printer routine in the 3 NOPs. For each new line it must return
; with A = $0A, otherwise lines are not counted. X and Y may be changed
;
HALAYOUT   	NOP
          	NOP
          	NOP
          	CMP 	#$0A				; LF?
          	BNE 	HARET
          	INC 	LINECNTR
          	LDA 	LINECNTR
          	CMP 	#4					; heading?
          	BEQ 	HA36SP
          	CMP 	#$40				; end of page?
          	BNE 	HARET
HASKTONXT  	LDA 	#$0A
          	JSR 	OUTCHAR
;
; Go to the next page
;
HAPAGE     	LDA 	LINECNTR
          	CMP 	#$3F
          	BNE 	HATST4
          	LDA 	#$0A
          	BNE 	HALAYOUT
HATST4     	CMP 	#$46				; 66 lines further
          	BNE 	HASKTONXT
          	LDA 	#$04
          	STA 	LINECNTR
HA36SP     	LDA 	#$24				; 36 spaces before the page number
          	STA 	DELAY1
HANXTSP    	JSR 	OUTSP
          	DEC 	DELAY1
          	BNE 	HANXTSP
          	TYA
          	PHA
          	LDY 	#MESPAGE-MESERROR
          	JSR 	MESSAGE
          	PLA
          	TAY
          	LDA 	PAGENUMB
          	PHA
          	JSR 	OUTBYTE
          	PLA
          	SED
          	CLC
          	ADC 	#$01
          	CLD
          	STA 	PAGENUMB
          	JSR 	OUTCR
          	JSR 	OUTCR
HARET     	RTS
;
; >HARD SET n, CLEAR or PAGE.  n = page number
;
HARD       	JSR 	GETCRTUP
          	CMP 	#'P'
          	BEQ 	HASKIPP
          	STX 	PRINTCTL
          	CMP 	#'S'
          	BNE 	HASEPGNR
          	STX 	LINECNTR
          	INC 	PRINTCTL
HASEPGNR   	JSR 	NXTWORD
          	CPY 	#80
          	BCS 	MONLOOP14
          	LDX 	#PAGENUMB-TXST
          	JSR 	GETDECPARM
MONLOOP14  	JMP 	MONLOOP1

HASKIPP    	LDA 	PRINTCTL
          	BEQ 	HASEPGNR
          	TYA
          	PHA
          	JSR 	HAPAGE
          	PLA
          	TAY
          	JMP 	HASEPGNR
;
; >COPY x y z: copy lines y to z after line x
;
COPY       	JSR 	EXCOPY
          	JMP 	MONLOOP
;
; Make room after line x, copy the lines and give them all number x
; Error 12 if x is between y and z
;
EXCOPY     	JSR 	NXTLETTER
          	LDX 	#FIRST-TXST
          	JSR 	GETDECPARM
          	LDA 	FIRST
          	PHA
          	LDA 	FIRST+1
          	PHA
          	STY 	SAVE
          	JSR 	FINDLNGE
          	BPL 	CDESTFND
          	JSR 	NXTLILA
CDESTFND   	LDA 	SCRAT0
          	STA 	SCRAT3
          	LDA 	SCRAT0+1
          	STA 	SCRAT4
          	LDY 	SAVE
          	JSR 	NXTLETTER
          	JSR 	INFL
          	PHP
          	LDA 	LAST+1
          	CMP 	#$FF
          	BNE 	CFROM
          	JMP 	ERR.11				;MISSING PARM

CFROM     	JSR 	SR12SR0
          	PLP
          	BPL 	CUNTIL
          	JSR 	NXTLILA
CUNTIL     	JSR 	FIRSTLAST
          	JSR 	FNDEOF
          	BPL 	CCALCTP
          	JSR 	NXTLILA
CCALCTP     PLA
          	STA 	FIRST+1
          	PLA
          	STA 	FIRST
          	SEC
          	LDA 	SCRAT0
          	SBC 	SCRAT1
          	STA 	PC
          	LDA 	SCRAT0+1
          	SBC 	SCRAT2
          	STA 	PC+1
          	LDA 	PC
          	CLC
          	ADC 	TPRES
          	STA 	REL
          	PHA
          	LDA 	PC+1
          	ADC 	TPRES+1
          	STA 	REL+1
          	PHA
          	CMP 	TXEN+1
          	BEQ 	COVFLW
          	BCC 	CDU1
ERRF1     	JMP 	ERR.F				;TEXT FILE OVRFLW
;
COVFLW     	LDA 	REL
          	CMP 	TXEN
          	BCS 	ERRF1
CDU1     	LDA 	SCRAT4
          	CMP 	SCRAT0+1
          	BEQ 	CDU2
          	BCC 	CDF1
          	BCS 	CMOVED
;
CDU2     	LDA 	SCRAT3
          	CMP 	SCRAT0
          	BCS 	CMOVED
CDF1     	LDA 	SCRAT2
          	CMP 	SCRAT4
          	BEQ 	CDF22
          	BCC 	ERR121
          	BCS 	CADJFU
;
CDF22     	LDA 	SCRAT1
          	CMP 	SCRAT3
          	BCS 	CADJFU
ERR121     	JMP 	ERR.12				;OUT OF RANGE
;
CADJFU     	LDX 	#$02
CADJU      	CLC
          	LDA 	SCRAT0,X
          	ADC 	PC
          	STA 	SCRAT0,X
          	LDA 	SCRAT0+1,X
          	ADC 	PC+1
          	STA 	SCRAT0+1,X
          	DEX
          	DEX
          	BPL 	CADJU
          	LDX 	#$00
CMOVEUP    	JSR 	DECTPRES
          	JSR 	DECREL
          	LDA 	(TPRES,X)
          	STA 	(REL,X)
CMOVED     	LDA 	SCRAT4
          	CMP 	TPRES+1
          	BNE 	CMOVEUP
          	LDA 	SCRAT3
          	CMP 	TPRES
          	BNE 	CMOVEUP
          	LDA 	SCRAT1
          	PHA
          	LDA 	SCRAT2
          	PHA
          	LDA 	SCRAT3
          	STA 	PC
          	LDA 	SCRAT4
          	STA 	PC+1
CCOPYED1   	LDA 	SCRAT0
          	CMP 	SCRAT1
CCOPYED11   BNE 	CCOPY
          	LDA 	SCRAT0+1
          	CMP 	SCRAT2
          	BEQ 	CCOPYED
CCOPY     	LDA 	(SCRAT1,X)
          	STA 	(SCRAT3,X)
          	JSR 	INCSCR12
          	JSR 	INCSCR34
          	JMP 	CCOPYED1

CCOPYED    	PLA
          	STA 	SCRAT2
          	PLA
          	STA 	SCRAT1
          	PLA
          	STA 	TPRES+1
          	PLA
          	STA 	TPRES
          	JSR 	TXTEND0
          	LDA 	SCRAT0+1
          	PHA
          	LDA 	SCRAT0
          	PHA
          	LDY 	#$02
          	LDA 	(SCRAT3),Y
          	PHA
          	LDA 	#$00
          	STA 	(SCRAT3),Y
          	STA 	LAST
          	STA 	LAST+1
          	LDA 	PC
          	STA 	SCRAT0
          	LDA 	PC+1
          	STA 	SCRAT0+1
          	LDA 	(SCRAT0),Y
          	BEQ 	CDONE
          	JSR 	RENUMB
CDONE     	PLA
          	STA 	(SCRAT3),Y
          	PLA
          	STA 	SCRAT0
          	PLA
          	STA 	SCRAT0+1
          	RTS
;
; FIRST = LAST
;
FIRSTLAST   LDA 	LAST
          	STA 	FIRST
          	LDA 	LAST+1
          	STA 	FIRST+1
          	RTS
;
; >MOVE x y z: copy, then delete the original lines
;
MOVE       	JSR 	EXCOPY
          	JSR 	MOVEDOWN
          	JMP 	MONLOOP
;
; >DELETE x y.
;
DELETE     	JSR 	NXTLETTER
          	CPY 	#64
          	BCC 	DPARMS
          	JMP 	ERR.11					;MISSING PARM
;
DPARMS     	JSR 	INFL
          	BEQ 	ERR122
          	PHP
          	JSR 	SR12SR0
          	JSR 	FIRSTLAST
          	PLP
          	BPL 	DUNTIL
          	JSR 	NXTLILA
DUNTIL     	JSR 	FNDEOF
          	BPL 	DDELETE
          	JSR 	NXTLILA
DDELETE    	JSR 	MOVEDOWN
          	JMP 	MONLOOP
;
ERR122     	JMP 	ERR.12
;
; >SET ts te ls le bs: change the memory areas. Without parameters print them
;
SET        	INC 	PASS
          	STX 	HEXDEC
NEWBOUNDS  	CPY 	#$50
          	BCS 	PRBOUNDS
          	TXA
          	PHA
          	LDX 	#$00
          	JSR 	OPERTST
          	PLA
          	TAX
          	LDA 	PROCADDRS
          	STA 	TXST,X
          	INX
          	LDA 	PROCADDRS+1
          	STA 	TXST,X
          	INX
          	JSR 	NXTLETTER
          	CPX 	#$08
          	BCC 	NEWBOUNDS
          	CPY 	#$50
          	BCS 	PRBOUNDS
          	LDX 	#$00
          	JSR 	OPERTST
          	LDA 	PROCADDRS
          	STA 	PURECL
          	LDA 	PROCADDRS+1
          	STA 	PURECH
          	JSR 	CLRTXTST
;
; Print the memory areas and the present end of text and label file
;
PRBOUNDS   	LDX 	#$00
          	JSR 	OUTCR
PRBTXST    	LDA 	TXST+1,X
          	JSR 	OUTBYTE
          	LDA 	TXST,X
          	JSR 	OUTBYTE
          	CPX 	#$00
          	BNE 	PRB2SP
PRB     	LDA 	#'-'
          	JSR 	OUTCHAR
          	JMP 	PRBPRES
;
PRB2SP     	CPX 	#$04
          	BEQ 	PRB
          	JSR 	OUT2SP
PRBPRES    	INX
          	INX
          	CPX 	#$08
          	BCC 	PRBTXST
          	LDA 	PURECH
          	JSR 	OUTBYTE
          	LDA 	PURECL
          	JSR 	OUTBYTE
          	JSR 	OUTCR
          	LDA 	TPRES+1
          	JSR 	OUTBYTE
          	LDA 	TPRES
          	JSR 	OUTBYTE
          	JSR 	OUT2SP
          	LDA 	SPRES+1
          	JSR 	OUTBYTE
          	LDA 	SPRES
          	JSR 	OUTBYTE
          	JSR 	OUTCR
          	JMP 	MONLOOP
;
; >DUPLICATE Fw: copy files from tape 1 to 0 until file w or the end mark
;
DUPLCT     	JSR 	GETFILNO
DUPLCT1    	STX 	FILENO
          	JSR 	GCLEAR
          	LDA 	HFILENO
          	STA 	FILENO
          	CMP 	#$EE
          	BEQ 	MONLOOP111
          	CMP 	LAST
          	BEQ 	MONLOOP111
          	JSR 	HFLTXTADS
          	JSR 	PUTIT
          	JMP 	DUPLCT1

MONLOOP111 	JMP 	MONLOOP
;
; File header = whole text file
;
HFLTXTADS  	LDX 	#$01
HFLNXT     	LDA 	TXST,X
          	STA 	HSTART,X
          	LDA 	TPRES,X
          	STA 	HEND,X
          	DEX
          	BPL 	HFLNXT
          	INX
          	RTS
;
; >ENTER name: output to disk, without a name output to tape again
;
ENTER		STX 	DISCO
			CPY 	#80
          	BCS 	ENTER2
          	INC 	DISCO
ENTER2   	JSR 	ENTER1
          	JMP 	MONLOOP

ENTER1    	JMP 	(DISC1)
;
; >LOOKUP name: input from disk, without a name input from tape again
;
LOOKUP     	STX 	DISCI
          	CPY 	#$50
          	BCS 	LOOKUP2
          	INC 	DISCI
LOOKUP2   	JSR 	LOOKUP1
          	JMP 	MONLOOP
;
LOOKUP1    	JMP 	(DISC2)
;
; >DC string: pass a command to the disk operating system
;
DISCCOM    	JSR 	DISCCOM1
          	JMP 	MONLOOP

DISCCOM1   	JMP 	(DISCCVEC)
;
; Print A. After a CR test if a key is pressed: that is a break
; Warning: a key typed too early, during the CR, is taken as a break too.
; Then only ^Q (continue), ^O (continue without output) and the keys in INTSTCHR work
;
PRBRKTST    JSR 	PRINTTSTO
          	CMP 	#$0D				; CR
          	NOP
          	BNE 	RETPB
          	NOP
          	JSR 	BRKTST
          	BCC 	RETPB
          	PHA
          	NOP
          	NOP
BROKEN     	JSR 	INTSTCHR
          	CMP 	#$0F				; SI? (^O)
          	BNE 	GOON1
          	LDA 	#$0D				; CR
          	NOP
          	NOP
          	NOP
          	JSR 	JMPPRINT
          	PLA
          	RTS
;
GOON1     	CMP 	#$11				; ^Q: continue
          	BNE 	BROKEN
          	PLA
RETPB      	RTS
;
; Print A if output is not suppressed. Control characters are printed as ^c
;
PRINTTSTO  	AND 	#$7F
          	PHA
          	LDA 	SUPPRESS0
          	BEQ 	TESTCCHAR
          	PLA
          	RTS
;
TESTCCHAR   PLA
          	PHA
          	CMP 	#$00				; nul?
          	BEQ 	NOCCHAR
          	CMP 	#$1B				; Escape
          	BEQ 	NOCCHAR
          	CMP 	#$0D				; CR?
          	BEQ 	NOCCHAR
          	CMP 	#$0A				; LF
          	BEQ 	NOCCHAR
          	CMP 	#$07				; Bell?
          	BEQ 	NOCCHAR
          	CMP 	#$08				; BS
          	BEQ 	NOCCHAR
          	CMP 	#$20				; SP?
          	BCS 	NOCCHAR
          	PHA
          	LDA 	#'^'				;
          	JSR 	JMPPRINT
          	PLA
          	CLC
          	ADC 	#$40
NOCCHAR     JSR 	JMPPRINT
          	PLA
          	RTS
;
JMPPRINT   	JMP 	PRINT
;
; Read a character and handle the control keys
;   ^Z command loop  ^C monitor  ^Y jump to $0000  ^B jump to $0006 (BASIC)
;   ^O output off    ^T n switch tape motor n
;
INTSTCHR   	LDA 	#$00
          	STA 	SUPPRESS0
INAGN     	JSR 	INCHAR
          	CMP 	#$00				; NUL?
          	BEQ 	INAGN
          	CMP 	#$1A				; ^Z
          	BNE 	TSTC
          	JMP 	MONLOOP
;
TSTC      	CMP 	#$03
          	BNE 	TSTY
          	JMP 	BREAK
;
TSTY      	CMP 	#$19				; EM? (^Y)
          	BNE 	TSTSTX
EXIT0000   	JMP 	NULVECTOR

TSTSTX     	CMP 	#$02				; STX?
          	BNE 	TSTBEL
          	NOP
          	NOP
          	NOP
          	NOP
          	NOP
          	JMP 	BASVECTOR

TSTBEL    	CMP 	#$07				; Bell?
          	BNE 	TSTSI
          	NOP
          	NOP
          	NOP
TSTSI     	CMP 	#$0F				; SI? ^O
          	BNE 	TSTDC4
          	INC 	SUPPRESS0
          	RTS
;
TSTDC4     	CMP 	#$14				; DC4? ^T?
          	BNE 	RET5
          	JSR 	INCHAR
          	CMP 	#'0'
          	BEQ 	TD0TGGL
          	CMP 	#'1'
          	BNE 	RET5
          	LDA 	CPORT				; tape motor 1
          	EOR 	#$02
          	STA 	CPORT
          	JMP 	RETCAN

TD0TGGL    	LDA 	CPORT				; tape motor 0
          	EOR 	#$01
          	STA 	CPORT
RETCAN     	LDA 	#$18				; CAN (^X)
RET5     	RTS
;
; read KIM character
;
; Read a character from the terminal
; The KIM-1 echoes in hardware. If you can prevent that, put JSR PRINTTSTO in the
; 3 NOPs after ECHO
;
INCHAR     	JSR 	GETCH
          	AND 	#$7F
          	PHA
          	LDA 	TABSN
          	BNE 	ECHO
          	PLA
          	PHA
          	CMP 	#$11				; DC1? ^Q
          	BEQ 	NOECHO
          	CMP 	#$09				; tab?
          	BEQ 	NOECHO
ECHO     	PLA
          	NOP
          	NOP
          	NOP
          	RTS
;
NOECHO     	PLA
          	RTS
;
; Not a 6502 instruction: conditional operator or macro call
;
IFPSEU1     LDX 	#$00
          	LDA 	CRT+3,Y
          	CMP 	#$20
          	BNE 	MACRO1
          	JSR 	SRCHAT
MACRO1     	LDA 	#$01
          	STA 	MACSRCH
          	JSR 	EVLABEX
          	BCS 	MFOUND
ILLMNEM    	JSR 	ERR.2				 ;ILLEGAL MNEMONIC
          	JMP 	ASGOON
;
; Macro name found, ADDRS = address of the .MD line.
; It must be before the line we are in now (TOP), otherwise error 20
;
MFOUND   	LDA 	SYMBOLIC
          	BEQ 	ILLMNEM
          	LDA 	CRT,Y
          	CMP 	#$20
          	BEQ 	MDEFD1
          	JSR 	ERR.2
          	JMP 	ASGOON

MDEFD1     	LDA 	TOP+1
          	CMP 	ADDRS+1
          	BEQ 	MDEFD22
          	BCS 	MPARMS1
MNOTDEFD   	LDX 	#$20
          	JSR 	ERR.0
          	JMP 	ASGOON
;
MDEFD22    	LDA 	TOP
          	CMP 	ADDRS
          	BCC 	MNOTDEFD
MPARMS1    	LDA 	ADDRS+1
          	PHA
          	LDA 	ADDRS
          	PHA
          	STX 	MACSRCH
          	STX 	CRTEX
          	JSR 	NXTWORD
          	CPY 	#80
          	BCS 	MCALLEXP
          	CMP 	#$3B				; ';'
          	BEQ 	MCALLEXP
          	CMP 	#'('
          	BEQ 	MPARMIN
          	JSR 	ERR.A
          	PLA
          	PLA
          	JMP 	ASGOON
;
; Macro call: evaluate the parameters and keep them in CRTEX
; CRTEX = number of parameters, the values follow
;
MPARMIN    	INY
MNXTPARM    JSR 	NXTLETTER
          	CPY 	#$50
          	BCS 	MCALLEXP
          	LDA 	CRT,Y
          	CMP 	#')'
          	BEQ 	MCALLEXP
          	TXA
          	PHA
          	LDX 	#$00
          	JSR 	GETOPER
          	PLA
          	TAX
          	LDA 	PROCADDRS
          	STA 	CRTEX+1 ,X
          	LDA 	PROCADDRS+1
          	INX
          	STA 	CRTEX+1 ,X
          	INX
          	INC 	CRTEX
          	BNE 	MNXTPARM
;
; Continue at the .MD line, its address goes on the stack.  Max 31 deep
;
MCALLEXP   	LDX 	#$00
          	PLA
          	STA 	SCRAT0
          	PLA
          	STA 	SCRAT0+1
          	PHA
          	LDA 	SCRAT0
          	PHA
          	JSR 	PRASLIN
          	LDA 	#$01
          	STA 	CALLEXP
          	INC 	MACEXPAND
          	LDA 	MACEXPAND
          	CMP 	#$20				; 32 levels: stack full
          	BCC 	ASLINE1
          	LDX 	#$24
          	STX 	TERM				; stop
          	JMP 	ERR.0					;TOO MANY NESTED MACROS
;
ASLINE1    	JMP 	ASLINE
;
; Search 3 characters from CRT,Y in the table at ATCOND+X, address follows
; If found: does not return, jumps to the routine with X = 0, Y = next word
; Not found: X = 0, A = 0
;
SRCHAT     	LDA 	CRT,Y
          	JSR 	UPPERCASE
          	CMP 	ATCOND,X
          	BNE 	SRATNXT
          	LDA 	CRT+1,Y
          	JSR 	UPPERCASE
          	CMP 	ATCOND+1,X
          	BNE 	SRATNXT
          	LDA 	CRT+2,Y
          	JSR 	UPPERCASE
          	CMP 	ATCOND+2,X
          	BNE 	SRATNXT
          	LDA 	ATCOND+3,X
          	STA 	SCRAT3
          	LDA 	ATCOND+4,X
          	STA 	SCRAT4
          	PLA
          	PLA
          	INY
          	INY
          	INY
          	LDX 	#$00
          	JMP 	EXPSEU
;
SRATNXT    	INX
          	INX
          	INX
          	INX
          	INX
          	LDA 	ATCOND,X
          	BNE 	SRCHAT
          	LDX 	#$00
          	RTS
;
; Tables for SRCHAT. A search goes on until the first 0, so a search from ATCOND
; also finds *** and .EN
;
ATCOND 		.TEXT	"IFE"
			.WORD 	IFE			; assemble if = 0
			.TEXT	"IFN"
			.WORD	IFN			; assemble if <> 0
			.TEXT	"IFP"
			.WORD	IFP			; assemble if >= 0
			.TEXT	"IFM"
			.WORD	IFM			; assemble if < 0
			.TEXT	"SET"
			.WORD	SETLABEL	; SET label=expression
;
ATSTARS		.BYTE 	$2A
			.BYTE 	$2A
			.BYTE 	$2A
			.WORD  	STARS		; *** end of conditional block
			.TEXT   ".EN"
			.WORD	EN			; .EN  end of source
			.BYTE   $00
;
ATMEMDEN	.TEXT	".ME"
			.WORD	MEINP		; .ME ends the macro definition
			.TEXT	".MD"
			.WORD	ILLNEST		; .MD inside a macro definition
			.TEXT	".EN"
			.WORD	EN			; .EN  end of source
			.BYTE 	$00

ATINDXY 	.TEXT	",X)"
			.WORD	INDX		; (zp,X)
			.TEXT 	"),Y"
			.WORD	INDY		; (zp),Y
			.BYTE 	$00
;
ATZXY 		.TEXT	",X "
			.WORD	ZEROX		; zp,X
			.TEXT 	",Y "
			.WORD	ZEROY		; zp,Y
			.BYTE 	$00
;
ATAXY 		.TEXT	",X "
			.WORD	ABSX		; abs,X
			.TEXT	",Y "
			.WORD	ABSY		; abs,Y
			.BYTE	$00
;
ATLABLH 	.TEXT	"#L,"
			.WORD	IMMLABL		; #L,label = low byte
			.TEXT	"#H,"
			.WORD	IMMLABH		; #H,label = high byte
			.BYTE 	$00

STARS     	STX 	CONDSUP
          	JMP 	ASGOON
;
MEINP		STX 	MACSUPPRS
          	JMP 	ASGOON
;
ILLNEST    	LDX 	#$29
          	JSR 	ERR.0				 ;ILL NESTED DEFINITION
          	JMP 	ASGOON
;
; Conditional assembly. IFGETOPER sets CONDSUP, it is cleared if the condition is true
;
IFE        	JSR 	IFGETOPER
          	LDA 	PROCADDRS
          	BNE 	ASGOON8
          	LDA 	PROCADDRS+1
          	BNE 	ASGOON8
IFNOSUPR    STX 	CONDSUP
ASGOON8    	JMP 	ASGOON
;
IFN        	JSR 	IFGETOPER
          	LDA 	PROCADDRS
          	BNE 	IFNOSUPR
          	LDA 	PROCADDRS+1
          	BEQ 	ASGOON8
          	BNE 	IFNOSUPR
;
IFP        	JSR 	IFGETOPER
          	LDA 	PROCADDRS+1
          	BMI 	ASGOON9
          	STX 	CONDSUP
ASGOON9    	JMP 	ASGOON

IFM        	JSR 	IFGETOPER
          	LDA 	PROCADDRS+1
          	BPL 	ASGOONA
			STX 	CONDSUP
ASGOONA     JMP 	ASGOON

IFGETOPER   STY 	CONDSUP
IFSGET     	JSR 	NXTLETTER
          	JSR 	OPERTST
          	LDA 	ADDPAD
          	BEQ 	IFSGOT
IFSERR     	STY 	TERM
          	JSR 	ERR.4				;OPERAND UNDEFINED
IFSGOT     	RTS
;
ES         	STY 	LSTEXPOB
          	JMP 	ASGOON
;
EC         	STX 	LSTEXPOB
          	JMP 	ASGOON
;
; SET label=expression: change the value of a label
;
SETLABEL   	JSR 	EVLABEX
          	BCS 	SETSYMB1
          	JMP 	IFSERR

SETSYMB1   	LDA 	SYMBOLIC
          	BNE 	SETOPR1
          	LDX 	#$2A
          	JSR 	ERR.0				;MUST BE SYBOLIC (SET)
          	JMP 	ASGOON

SETOPR1    	JSR 	NXTLETTER
          	LDA 	CRT,Y
          	CMP 	#'='
          	BEQ 	SETLABEL1
          	JSR 	ERR.A
          	JMP 	ASGOON
;
SETLABEL1  	LDA 	SCRAT0+1
          	PHA
          	LDA 	SCRAT0
          	PHA
          	INY
          	JSR 	IFSGET
          	PLA
          	STA 	SCRAT0
          	PLA
          	STA 	SCRAT0+1
          	LDY 	#$00
          	LDA 	PROCADDRS
          	STA 	(SCRAT0),Y
          	LDA 	PROCADDRS+1
          	INY
          	STA 	(SCRAT0),Y
          	JMP 	ASGOON
;
; .MD in a definition: skip lines until .ME.  Pass 1 stores the address of this
; line in the label.  In a call: the parameters get their values
;
MD        	LDA 	MACEXPAND
          	BEQ 	MINPUT
          	LDA 	CALLEXP
          	BNE 	MEXPAND
          	LDX 	#$29				; .MD inside a macro
          	JSR 	ERR.0
          	JMP 	ASGOON
;
MINPUT     	INC 	MACSUPPRS
          	LDA 	PASS
          	BNE 	ASGOONB
          	LDY 	#$00
          	PLA
          	STA 	(SCRAT0),Y
          	PLA
          	PHA
          	INY
          	STA 	(SCRAT0),Y
          	DEY
          	LDA 	(SCRAT0),Y
          	PHA
ASGOONB    	JMP 	ASGOON
;
; Macro call: new sequence number, dummy labels get the values from CRTEX
;
MEXPAND    	INC 	MACSEQ
          	BNE 	EXPPARMS1
          	INC 	MACSEQ+1
          	BNE 	EXPPARMS1
          	LDX 	#$2E
          	JSR 	ERR.0					;MAC # OVRFLW
EXPPARMS1  	STX 	CALLEXP
          	STX 	MACSRCH
          	LDA 	CRTEX
          	BEQ 	EXPNOPARM
          	LDA 	CRT,Y
          	CMP 	#'('
          	BEQ 	EXPFETCH
EXPPRMERR  	LDX 	#$25
          	JSR 	ERR.0					;MACRO PARM MISMATCH
EXME1     	JMP 	EXME
;
EXPFETCH   	STX 	SAVEX
          	INY
EXPNXTPRM  	JSR 	NXTLETTER
          	CMP 	#$3B					; ';'
          	BEQ 	EXPALL1
          	CPY 	#$50
          	BCS 	EXPALL1
          	CMP 	#')'
          	BEQ 	EXPALL1
          	STY 	SAVEY
          	JSR 	EVLABEX
          	BCS 	EXPACTUAL
          	LDY 	SAVEY
          	JSR 	NEWLABEL
          	BCS 	EXME1
EXPACTUAL   STY 	SAVEY
          	LDY 	#$00
          	LDX 	SAVEX
          	LDA 	CRTEX+1 ,X
          	STA 	(SCRAT0),Y
          	INX
          	LDA 	CRTEX+1 ,X
          	INX
          	INY
          	STA 	(SCRAT0),Y
          	LDY 	SAVEY
          	STX 	SAVEX
          	LDX 	#$00
          	DEC 	CRTEX
          	BMI 	EXPPRMERR
          	JSR 	COMP
          	JMP 	EXPNXTPRM

EXPALL1    	LDA 	CRTEX
          	BNE 	EXPPRMERR
ASGOONC    	JMP 	ASGOON

EXPNOPARM  	LDA 	CRT,Y
          	CMP 	#$3B					; ';'
          	BEQ 	ASGOONC
          	CPY 	#$50
          	BCS 	ASGOONC
          	BCC 	EXPPRMERR
;
; .ME: end of a definition, or return from a macro call
;
ME         	LDA 	MACEXPAND
          	BNE 	EXME
          	STX 	MACSUPPRS
          	JMP 	ASGOON
;
EXME      	STX 	LN2BOUT
          	DEC 	MACEXPAND
          	BMI 	NOMDER
          	BEQ 	MRETURN
          	DEC 	MACSEQ				; back to the sequence number of the calling macro
          	LDA 	MACSEQ
          	CMP 	#$FF
          	BNE 	MRETURN
          	DEC 	MACSEQ+1
MRETURN    	PLA
          	PLA
          	JMP 	ASGOON
;
NOMDER     	STX 	MACEXPAND
          	LDX 	#$2B
          	JSR 	ERR.0
          	JMP 	ASGOON
;
; break test
;
; Break test, called after each CR.  Out: C=1 if a key was pressed
; The start bit of a character makes bit 7 of SAD 0
;
BRKTST     	BIT 	SAD			; look at KIM TTY input bit
          	CLC 					; clear carry, no break
          	BMI 	BRKRET			; no break
BRKEND     	BIT 	SAD
          	BPL 	BRKEND			; wait for end of break
          	JSR 	GETCH			; get typed character and discard
          	SEC 					; Carry set: it was break
BRKRET     	RTS
;
; Wait A*A*A loops, 33 ms for $1F.  Used after CR and LF for slow terminals
;
WAIT     	PHA
WAIT1     	PHA
WAIT2     	SBC 	#$01
          	BNE 	WAIT2
          	PLA
          	SBC 	#$01
          	BNE 	WAIT1
          	PLA
          	SBC 	#$01
          	BNE 	WAIT
          	RTS
;
; Load TSTART..TEND from tape or disk.  Out: Z=1 if ok
;
LOADER     	LDA 	DISCI
          	BEQ  	TAPELOAD
          	JSR 	DISCLOAD
          	RTS
;
DISCLOAD    JMP 	(DISCIVEC)
;
TAPELOAD    JMP 	LOADEXT
;
; Set the BRK vector to the KIM monitor, tape port bits 0, 1 and 3 to output
;
INIT     	LDA 	#KIMSAVE&$FF		; load KIM IRQ/BRK vector
          	STA 	IRQVEC
          	LDA 	#KIMSAVE/256
          	STA 	IRQVEC+1
          	LDA 	CPORTD	; tape motors off
          	ORA 	#$0B				; motor 0, motor 1, tape out
          	STA 	CPORTD
          	RTS
;
 BRK
          	BRK
          	BRK
          	BRK
          	BRK
          	BRK
          	BRK
          	BRK
          	BRK
          	BRK
          	BRK
          	BRK
          	BRK
          	BRK
          	BRK
;
; Save TSTART..TEND to tape or disk
;
SAVER   	LDA 	DISCO
          	BEQ 	TAPESAVE
          	JSR 	DISCSAVE
          	RTS
;
DISCSAVE   	JMP 	(DISCOVEC)
;
TAPESAVE  	JMP 	SAVEEXT
;
; After CR: wait, line feed, wait
;
WAITLF     	LDA 	#$1F
          	JSR 	WAIT
          	LDA 	#$0A
          	JSR 	PRINT
          	LDA 	#$1E				; FIX: was $1F
          	JSR 	WAIT
          	NOP
          	NOP
          	RTS					; FIX: was NOP
;
; Print A on the terminal, add a line feed to CR
; Change the 5 NOPs to  LDY PRINTCTL, BNE to the PLA  if terminal and printer are the
; same device
;
PRINT     	PHA
          	NOP
          	NOP
          	NOP
          	NOP
          	NOP
          	JSR 	OUTCH			; KIM TTY in character
          	PLA
          	CMP 	#$0D
          	BEQ 	WAITLF			; echo CR with linefeed
          	RTS
;
          	BRK
          	BRK
          	BRK
          	BRK
          	.BYTE $22
          	BRK
          	.BYTE $FF    ;%11111111
          	.BYTE $FF    ;%11111111
          	.BYTE $FF    ;%11111111
;
; fast cassette interface?
;
; Fast Cassette: save START..END-1
; A bit is one pulse: 1 = about 430 us high, 0 = about 190 us, then low for about
; the same time (at 1 MHz)
; A byte is a 1 bit, 8 data bits (bit 7 first) and a 0 bit
; Record: 224 times sync $16 with 16 zero bits, $0F, data, 16 bit checksum
;
SAVEEXT     LDA 	CPORTD				; tape motor Data direction
          	ORA 	#$08				; bit 3 cassette out
          	STA 	CPORTD
;
          	LDA 	#$E0				; 224 sync bytes
          	STA 	COUNT
LOOPRECST  	LDA 	#$16
          	JSR 	WRITEBYTE
;
          	LDA 	#$10
          	STA 	SYNCCOUNT			; 16 zero bits after each sync
LOOPDELSY  	JSR 	OUTZERO
          	DEC 	FORMBYTE
          	BNE 	LOOPDELSY
;
          	DEC 	COUNT
          	BNE 	LOOPRECST
;
          	JSR 	MOVESTAD			; Start > Address
;
			LDA		#$0F				; record start char.
          	JSR 	WRITEBYTE
;
          	LDX 	#$00
          	STX 	CHECKSUM
          	STX 	CHECKSUM+1

LOOPDATA   	LDA 	(ADDR,X)
          	JSR 	WRITEBYTE
          	JSR 	INCCOMP
          	BCC 	LOOPDATA
; write checksum
          	LDA 	CHECKSUM+1
          	PHA
          	LDA 	CHECKSUM
          	JSR 	WRITEBYTE
          	PLA
;
; Write byte A
;
WRITEBYTE   STA 	FORMBYTE
          	JSR 	CHKSUMADD			; update checksum
          	JSR 	OUTONE
          	LDA 	#$08				; 8 bits
          	STA 	BITCOUNT
DATALOOP   	ASL 	FORMBYTE			; shift left into carry
          	BCC 	ZEROBIT
          	JSR 	OUTONE
          	BEQ 	CKENDBY
ZEROBIT    	JSR 	OUTZERO
CKENDBY    	DEC 	BITCOUNT
          	BNE 	DATALOOP
;
; output a zero to tape
;
OUTZERO     LDA 	#$20				; 32 loops of 5 cycles
;
; write to tape
;
WRITE     	PHA
          	LDA 	CPORT
          	ORA 	#$08				; Out a '1' on bit 3
          	STA 	CPORT
          	PLA
          	PHA
          	TAX
          	JSR 	LOOPD
          	LDA 	CPORT
          	AND 	#$F7				; Out a '0 on bit 3
          	STA 	CPORT
          	PLA
          	TAX 						; delay constant
LOOPD     	DEX
          	BNE 	LOOPD
          	RTS
;
;
;
OUTONE     	LDA 	#$50				; 80 loops of 5 cycles
          	BNE 	WRITE
;
;	Delay for '0 time for read
;
READDELAY     	LDX 	#$30			; 48 loops of 5 cycles
          	BNE 	LOOPD
;
; Move from Start Address to ADDR
;
MOVESTAD    LDA  	START
          	STA 	ADDR
          	LDA 	START+1
          	STA 	ADDR+1
          	RTS

INCCOMP    	INC 	ADDR
          	BNE 	SKIPINC
          	INC 	ADDR+1
SKIPINC    	LDA 	ADDR+1
          	CMP 	END+1
          	BCC 	NOTEND
          	LDA 	ADDR
          	CMP 	END
          	BCC 	NOTEND
          	SEC
NOTEND     	RTS
;
; Read from tape to (start) to (end)
;
; Fast Cassette: load a record.  Out: Z=1 if the checksum is ok
;
LOADEXT     LDX 	#$00
          	STX 	COUNT
LOOPLOAD 	JSR 	READBYTE
          	CMP 	#$16					; sync
          	BNE 	SKIP1
          	INC 	COUNT
          	BNE 	LOOPLOAD
;
SKIP1     	LDY 	COUNT
          	CPY 	#$0A					; at least 10 syncs
          	BCC 	LOADEXT
          	CMP 	#$0F					; record start?
          	BNE 	LOADEXT
          	LDY 	#$00
          	STY 	CHECKSUM
          	STY 	CHECKSUM+1
          	JSR 	MOVESTAD
;
; Now load data
;
LOOP69     	JSR 	READBYTE
          	LDY 	LOADNO
          	BEQ 	SKIPSTORE
          	STA 	(ADDR,X)
SKIPSTORE  	JSR 	INCCOMP
          	BCC 	LOOP69
          	LDA 	CHECKSUM+1
          	PHA
          	LDA 	CHECKSUM
          	PHA
          	JSR 	READBYTE
          	PLA
          	CMP 	FORMBYTE				; check checksum
          	BNE 	RETURN
          	JSR 	READBYTE
          	PLA
          	CMP 	FORMBYTE
          	RTS
RETURN     	PLA
          	LDA 	#$FF					; clear Z
          	RTS
;
; Read a byte form tape
;
; Read a byte. The bit is read about 250 us after the start of the pulse:
; then a 1 is still high and a 0 is already low
;
READBYTE   	JSR 	INPORT
          	BNE 	READBYTE
WAITFOR1   	JSR 	INPORT
          	BEQ 	WAITFOR1				; loop until 1
;
          	JSR 	READDELAY
          	JSR 	INPORT
          	BEQ 	WAITFOR1
;
WAITFOR0   	JSR 	INPORT
          	BNE 	WAITFOR0				; wait till end of start bit
          	LDA 	#$08
          	STA 	BITCOUNT
;
WAITTOON   	JSR 	INPORT
          	BEQ 	WAITTOON				; loop unitl 1
          	JSR 	READDELAY
          	JSR 	INPORT
          	BEQ 	PROCESS0				; if '0' then zero else one
PROCESS1   	JSR 	INPORT
          	BNE 	PROCESS1				; loop until '0'
          	SEC
          	BCS 	ROTATEIN
PROCESS0   	CLC
ROTATEIN    ROL 	FORMBYTE				; rotate carry
          	DEC 	BITCOUNT
          	BNE 	WAITTOON
          	LDA 	FORMBYTE
          	JSR 	CHKSUMADD
          	LDA 	FORMBYTE
          	RTS
;
; input from tape
;
          	LDA 	CPORT				; old version of INPORT, not used
          	AND 	#$04
          	RTS
;
; Update checksum
;
; Add A to the 16 bit checksum
;
CHKSUMADD   CLC
          	CLD
          	ADC 	CHECKSUM
          	STA 	CHECKSUM
          	LDA 	#$00
          	ADC 	CHECKSUM+1
          	STA 	CHECKSUM+1
          	RTS
;
; Start here to load from the KIM monitor, with LOADNO, START and END filled in
; Stops with A = 00 good load, EE error
;
LOADENTRY  	JSR 	LOADEXT
          	BNE 	BAD
          	LDA 	#$00
B     		BRK
          	NOP
          	NOP
          	JMP 	LOADENTRY
BAD     	LDA 	#$EE
			BNE 	B
;
; Start here to save from the KIM monitor
;
RECORDENT  	JSR 	SAVEEXT
          	BRK
          	NOP
          	NOP
          	JMP 	RECORDENT
;
; Read the tape input.  Z=1 if low
; Change AND #$FF to EOR #$FF if your recorder inverts the signal
;
INPORT     	LDA 	CPORT
          	AND 	#$FF
          	AND 	#$04
          	RTS
;
          	.END
