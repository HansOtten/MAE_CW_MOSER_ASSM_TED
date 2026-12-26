# MAEEDIT

CW Moser's MAE ASSM/TED assembler for the KIM-1 with the full screen editor KIMEDIT (VT100, 80 x 24), in one program.

[![Watch the video](https://img.youtube.com/vi/2j31Yd3E4R8/hqdefault.jpg)](https://youtu.be/2j31Yd3E4R8)  
Click on the image above to watch a demo on youtube. 


| File | |
|---|---|
| `MAEEDIT.ASM` | source for PTASM |
| `MAEEDIT.BIN` | binary, load at `$2000` |

Build: `ptasm -65 -b MAEEDIT.ASM MAEEDIT.BIN`

It needs RAM from `$2000` to `$DFFF`, and a VT100 terminal on the TTY interface.

## Start

- `2000 G` cold start: the text is made empty.
- `2003 G` warm start: the text at `$7000` is kept. Use this after a reset, after your program ended in the monitor, or when you loaded a text from outside.

The prompt is `>`. Two letters of a command are enough.

## First program

Type `ED`, then this text, and `^Q` to leave the editor. Tab goes to the next multiple of 8.

```
; HELLO FOR THE KIM-1
         .BA $0200
         .OS
OUTCH    .DE $1EA0
;
!!!PRINT .MD (CHAR)
         LDA #CHAR
         JSR OUTCH
         .ME
;
START    LDX #0
LOOP     LDA TEXT,X
         BEQ DONE
         JSR OUTCH
         INX
         BNE LOOP
DONE     PRINT ($0D)
         PRINT ($0A)
         RTS
TEXT     .BY 'HELLO KIM-1' 0
         .EN
```

Then type `AS LIST` to assemble, and `RU START` to run it. It prints `HELLO KIM-1`.

After an error you see, for example, `!08 AT LINE 0012/00`: error 08 in line 12. `ED 12` opens the editor at that line. The lines are always counted 1, 2, 3 and so on.

## Editor

| Key | |
|---|---|
| Cursor keys, or `^E` `^X` `^S` `^D` | up, down, left, right |
| Home, End, or `^A` `^Z` | begin, end of the line |
| PgUp, PgDn, or `^U` `^P` | page up, down |
| Ctrl-Home, Ctrl-End, or `^T` `^Y` | begin, end of the text |
| Backspace or `^H`, Del | delete before, under the cursor |
| Ins or `^J` | insert or overwrite |
| `^B` | mark, then select with the cursor keys |
| `^C` `^K` `^V` | copy, cut, paste |
| `^F` `^G` `^R` | find, find next, replace |
| `^L` | go to a line, only Return draws the screen again |
| `^N` | new text |
| `^W` | store the text in memory, you stay in the editor |
| `^O` | load a text from another address in memory |
| `^Q` | store the text and go back to the `>` prompt |

## Commands

New: `EDIT` or `EDIT n`, the full screen editor, at line n.

The same as in ASSM/TED: `ASSEMBLE`, `BREAK`, `CLEAR`, `DC`, `DUPLICATE`, `ENTER`, `FORMAT`, `GET`, `HARD`, `LABELS`, `LOOKUP`, `MANUSCRIPT`, `OFF`, `ON`, `OUTPUT`, `PASS`, `PRINT`, `PUT`, `RUN`, `SET`, `USER`. All pseudo ops, macros and conditional assembly are also the same.

Gone, because the editor does this now: `AUTO`, `COPY`, `DELETE`, `FIND`, `MOVE`, `NUMBER`, the old `EDIT`, and typing lines with a number.

Two error numbers have another meaning: `10` is more than 9999 lines, `12` is a line longer than 250 characters.

`CLEAR` empties the text without a question.

## Memory

| Address | |
|---|---|
| `$0200`-`$13FF` | free for your program |
| `$2000`-`$5089` | MAEEDIT |
| `$5100`-`$51FF` | relocatable buffer |
| `$5200`-`$67FF` | label file |
| `$6800`-`$6FFF` | cut and paste |
| `$7000`-`$DFFF` | text |

ASSM/TED does not check where the object code goes. With `.OS`, keep your program out of the memory above. For a larger program make the text area smaller, for example `SET $7000 $BFFC`, then `$C000`-`$DFFF` is free. If `SET` changes the start of the text, the text is made empty.

The defaults are at the top of the source.

## Saving the text

**On tape.** `PUT F01` and `GET F01` as before. The tape format is that of ASSM/TED, so tapes can be exchanged with the original. `GET` numbers the lines again from 1.

**As a file, in the KIM-1 Simulator.** The text in memory is plain text: each line ends with CR, and there is a `$00` after the last line. `^W` shows the addresses, for example `Saved 7000-715D`. Save that part of memory. To get it back, load it at `$7000` and type `2003 G` in the monitor.

A text file from a PC, with CR LF or LF, can also be loaded at `$7000`. Put a `$00` behind it, then `2003 G`.

## What changed inside

- The text is plain text while you edit. A command that needs the line format of ASSM/TED changes it first, and changes it back at the end. That needs 1 byte more for each line, 2 for an empty line. If there is no room you get error `0F`.
- The room for patches is gone, so addresses in the manual are not valid for this version. The first words of the program point to the places you may want to change, see the source.
- There is no delay after CR and LF any more. A terminal that knows VT100 does not need it.
