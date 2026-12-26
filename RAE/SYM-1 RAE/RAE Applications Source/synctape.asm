0000                           ;Synertek Sync Tape Generator
0001                           ;
0002                           ;RAE settings:
0003                           ;
0004                           ;SET $1000 $3FFF $4000 $4FFF $5000
0005                           ;CLEAR
0006                           ;
0007                           ;
0008          .OS              ;Object Store
0009                           ;
0010                           ;
0011                           ;
0012                           ;
0013OUTBTH    .DE   $8F17      ;Sym-1 Format
0014OUTCHT    .DE   $8F5D      ;Kim-1 Format
0015TAPOUT    .DE   $A402      ;
0016START     .DE   $8DB6      ;Only works on Monitor 1.0
0017                           ;
0018                           ;Program Start
0019                           ;
0020          LDY   #$80       ;Mode = $80 for Sym-1, $00 for Kim format
0021          JSR   START      ;
0022          LDA   #$07       ;
0023          STA   TAPOUT     ;
0024SYNMOR    LDA   #$16       ;
0025          JSR   OUTBTH     ;OUTBTH for Sym-1, OUTCHT for Kim format
0026          JMP   SYNMOR     ;
0027                           ;
0028                           ;
0029                           ;
0030                           ;
9999          .EN              ;

