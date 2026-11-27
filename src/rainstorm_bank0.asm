;==============================================================================
; BANK 0 of RAINSTORM (file offset 0): the TIATracker music player, the songs
; and the YOU WIN screen (WinKernel0).
; Included by rainstorm.asm, which defines the tt_* variables and the stubs'
; bank-1 halves.  Both banks start with the same stubs at the same addresses:
; bank 1's MusicPlay/MusicStart do sta BANK0, the CPU then fetches the next
; instruction from here, and sta BANK1 below returns it to bank 1's rts.
; A power-up in this bank runs Reset's sta BANK1 and continues in bank 1.
;==============================================================================
        seg Bank0
        org $1000
        rorg $F000
        ds 3                    ; $F000 MusicPlay:  sta BANK0 (bank 1)
        jsr tt_Player           ; $F003
        sta BANK1               ; $F006
        ds 1                    ; $F009             rts (bank 1)
        ds 3                    ; $F00A MusicStart: sta BANK0 (bank 1)
        jsr MusicInit           ; $F00D
        sta BANK1               ; $F010
        ds 1                    ; $F013             rts (bank 1)
        ds 3                    ; $F014 WinKernel:  sta BANK0 (bank 1)
        jsr WinKernel0          ; $F017
        sta BANK1               ; $F01A
        ds 1                    ; $F01D             rts (bank 1)
Reset0  sta BANK1               ; $F01E Reset: the same instruction in both banks

; A = song number (SONG_*): start it from its first row.  The channels stay
; silent until the song's first notes.
MusicInit
        tay
        lda SongC0,y
        sta tt_cur_pat_index_c0
        lda SongC1,y
        sta tt_cur_pat_index_c1
        lda #0
        sta tt_timer            ; the next MusicPlay fetches the first row
        sta tt_cur_note_index_c0
        sta tt_cur_note_index_c1
        sta tt_cur_ins_c0       ; no note yet (TT_STARTS_WITH_NOTES = 0)
        sta tt_cur_ins_c1
        sta AUDV0
        sta AUDV1
        rts

        include "rainstorm_music.inc"   ; TT_* flags, instruments, patterns, sequences
        include "tt_player.asm"         ; tt_Player (written to be inlined: no rts of its own)
        ; falls into Explode: MusicPlay runs once a frame in every state but the title

;------------------------------------------------------------------------------
; The player explodes when the bolt hits (STATE_OVER, Phase 0: the frozen scene,
; Timer counting OVER_FREEZE..1).  By Timer:
;   90-82  the person flashes                    81-74  ... at double width
;   73-62  the burst (bank 1's Burst), double    61-42  the burst at quad width
;   41-1   nothing left
; with a BOOM on channel 0 (low noise fading out; the silent song plays then).
; Wider sprites grow to the right, so PlayerX steps left to keep them centred.
; In every other state this only keeps P0 at its normal width.
        SUBROUTINE
Explode
        ldx #0                  ; NUSIZ0
        lda State
        cmp #STATE_OVER
        bne .size
        lda Phase
        bne .size
        lda Timer
        cmp #42
        bcc .gone
        lsr
        lsr
        sec
        sbc #8                  ; volume 14 down to 2
        sta AUDV0
        lda #8                  ; white noise
        sta AUDC0
        lda #31                 ; lowest pitch
        sta AUDF0
        lda Frame
        and #3
        tay
        lda BoomColor,y
        sta COLUP0              ; (NewLevel sets the player's colour again)
        lda Timer
        cmp #82
        bcs .size
        ldx #5                  ; double width
        ldy #4
        cmp #81
        beq .shift
        ldy #8
        cmp #61
        bne .noShift
.shift  sty Tmp                 ; (free: the music player is done with tt_ptr)
        lda PlayerX
        sec
        sbc Tmp
        bcs .left
        lda #0
.left   cpy #8
        bne .store
        cmp #129                ; quad width is 32 pixels: keep it on the screen
        bcc .store
        lda #128
.store  sta PlayerX
.noShift
        lda Timer
        cmp #74
        bcs .size
        lda #<BURST_PTR
        sta PlayerPtr
        lda #>BURST_PTR
        sta PlayerPtr+1
        lda Timer
        cmp #62
        bcs .size
        ldx #7                  ; quad width
        bne .size               ; always
.gone   lda #0
        sta AUDV0
        lda #<(Zeros+JUMP_MAX-PLAYER_Y0)        ; as HideBolt hides the player
        sta PlayerPtr
        lda #>Zeros
        sta PlayerPtr+1
.size   stx NUSIZ0
        rts
BoomColor   .byte $0E,$1E,$2C,$4A       ; white, yellow, orange, red

;------------------------------------------------------------------------------
; The YOU WIN screen: all 192 visible lines (one sta WSYNC per line).
;   3 fireworks bands of 44 lines: 2 lines set-up, position line, HMOVE line,
;     then an 8-row burst (P1, quad width, WIN_ROW_LINES lines per row)
;   1 line | 6 blank | "YOU WIN" 41 lines (colour cycles) | 12 blank
; A burst runs through the 8 WinGfx frames, 8 game frames each; the bands are
; staggered (WinOfs) and every new burst gets another position and colour.
; Uses only RAM, TIA and this bank's tables; scratch: Tmp, Tmp2, Row, Obj and
; the sprite pointers (the title's InitScene sets those again).
WIN_ROW_LINES   = 5
        SUBROUTINE
WinKernel0                      ; the way here from the end of VBLANK is long: the first
        lda #2                  ; WSYNC below must come within that same line, so nothing
        sta Row                 ; else is set up here.  (Bank 1's TextKernel made the
                                ; background black; every kernel leaves PF and GRP0 blank.)
.band   sta WSYNC               ; line 1: burst step, brightness, graphics index
        lda #0
        sta GRP1                ; end of the burst above
        ldx Row
        lda Frame
        lsr
        lsr
        lsr
        clc
        adc WinOfs,x
        and #31
        sta Tmp                 ; step (bits 0-2) and burst number (bits 3-4)
        and #7
        tay
        lda WinLum,y
        sta Tmp2
        tya
        asl
        asl
        asl
        ora #7
        sta Obj                 ; WinGfx index of the frame's last byte (drawn first)
        sta WSYNC               ; line 2: colour and position
        lda #7
        sta NUSIZ1              ; quad width: a burst is 32 pixels wide
        lda Tmp
        lsr
        lsr
        lsr
        clc
        adc WinMix,x
        and #7
        tay
        lda WinHue,y
        ora Tmp2
        sta COLUP1
        lda WinX,y
        sec
        sta WSYNC               ; line 3: position P1 at pixel A
.div    sbc #15
        bcs .div
        eor #7
        asl
        asl
        asl
        asl
        sta HMP1
        sta RESP1
        sta WSYNC               ; line 4
        sta HMOVE               ; (its black bar is invisible on the black sky)
        ; BOOM: while this band's burst opens (steps 2 and 3, 16 frames) channel 1
        ; plays low noise, volume 15 down to 0.  (The win screen runs the silent
        ; song, which writes no audio, and a boom ends at volume 0 by itself.)
        lda Obj                 ; step*8 + 7
        and #$30
        cmp #$10
        bne .noBoom             ; not step 2 or 3
        lda Frame
        and #7
        eor #7                  ; 7..0 within a step (steps change when Frame & 7 = 0)
        ldy Obj
        cpy #3*8+7
        beq .vol
        ora #8                  ; step 2: 15..8
.vol    sta AUDV1
        lda #8                  ; white noise
        sta AUDC1
        lda #31                 ; lowest pitch
        sta AUDF1
.noBoom ldy Obj
.row    lda WinGfx,y
        ldx #WIN_ROW_LINES
.line   sta WSYNC
        sta GRP1
        dex
        bne .line
        dey
        tya
        and #7
        cmp #7
        bne .row
        dec Row
        bmi .bandsDone
        jmp .band
.bandsDone
        sta WSYNC
        lda #0
        sta GRP1
        sta NUSIZ1              ; back to the bolt's single width

        lda Frame               ; the text changes colour every 16 frames
        and #$F0
        ora #$0E
        sta COLUPF
        ldx #6
        jsr WinSkip
        ; 5-row playfield text, 8 lines per row (as bank 1's DrawText)
        lda #>Win_PF0L
        sta BoltPtr+1
        sta BoltPtr2+1
        sta PlayerPtr+1
        lda #<Win_PF0L
        sta BoltPtr
        lda #<Win_PF1L
        sta BoltPtr2
        lda #<Win_PF2L
        sta PlayerPtr
        lda #4
        sta Tmp                 ; row
        clc
.trow   ldx #8
.tline  sta WSYNC
        ldy Tmp                 ; 3
        lda (BoltPtr),y         ; 8
        sta PF0                 ; 11
        lda (BoltPtr2),y        ; 16
        sta PF1                 ; 19
        lda (PlayerPtr),y       ; 24
        sta PF2                 ; 27
        tya                     ; 29
        adc #15                 ; 31  right-half index (carry stays clear)
        tay                     ; 33
        lda (BoltPtr),y         ; 38
        sta PF0                 ; 41  right PF0 (28..49)
        lda (BoltPtr2),y        ; 46
        sta PF1                 ; 49  right PF1 (39..54)
        lda (PlayerPtr),y       ; 54
        sta PF2                 ; 57  right PF2 (50..65)
        dex
        bne .tline
        dec Tmp
        bpl .trow
        sta WSYNC
        lda #0
        sta PF0
        sta PF1
        sta PF2
        ldx #12
WinSkip sta WSYNC
        dex
        bne WinSkip
        rts

WinOfs      .byte 0,3,5         ; per band: step offset (staggers the bursts)
WinMix      .byte 0,3,6         ; per band: offset into WinX/WinHue
WinX        .byte 16,96,56,124,40,80,8,110
WinHue      .byte $40,$C0,$80,$10,$50,$A0,$30,$60
WinLum      .byte $0E,$0E,$0E,$0E,$0C,$0A,$06,$00
WinGfx      .byte $00,$00,$00,$18,$18,$00,$00,$00       ; rocket
            .byte $00,$00,$18,$3C,$3C,$18,$00,$00
            .byte $00,$24,$18,$66,$66,$18,$24,$00
            .byte $99,$5A,$3C,$E7,$E7,$3C,$5A,$99       ; full burst
            .byte $99,$42,$24,$81,$81,$24,$42,$99
            .byte $81,$42,$00,$81,$81,$00,$42,$81
            .byte $81,$00,$00,$00,$00,$00,$00,$81       ; last sparks
            .byte $00,$00,$00,$00,$00,$00,$00,$00
        include "rainstorm_win.inc"     ; Win_PF0L..PF2R (30 bytes, in one page)
        IF >Win_PF0L != >(Win_PF0L+29)
        ERR
        ENDIF

        echo "Bank 0 bytes free:", ($FFF8 - *)d

        rend
        org $1FFC
        rorg $FFFC
        .word Reset0
        .word Reset0
        rend
