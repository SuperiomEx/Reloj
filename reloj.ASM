;============================================
; reloj.asm
; Reloj digital con display de 7 segmentos
;============================================

format binary as 'img'
org 7c00h

;--------------------------------------------
; BOOTSECTOR - Carga el programa principal desde disco
;--------------------------------------------
    mov	ah,0x02      ;usar el BIOS para cargar
    mov	al,0x04      ;cantidad de sectores
    mov	ch,0x00
    mov	cl,0x02      ;a partir del segundo sector lógico
    mov	dh,0x00
    mov	dl,0x80      ;del primer disco duro
    mov	bx,0x800     ;y escribir el contenido en 0x800:0
    mov	es,bx
    mov	bx,0x0000
    @@: int	0x13
    jc	@b

    jmp	8000h	     ;poner en ejecución el código cargado

times 510-($-$$) db 0
         dw 0aa55h

;--------------------------------------------
; PROGRAMA PRINCIPAL - Ejecuta desde 8000h
;--------------------------------------------
org 8000h

;--------------------------------------------
; Constantes para display de 7 segmentos
;--------------------------------------------
CLOCK_X             equ 50
CLOCK_Y             equ 80
DIGIT_WIDTH         equ 30
DIGIT_HEIGHT        equ 50
SEGMENT_WIDTH       equ 20
SEGMENT_HEIGHT      equ 20
SEGMENT_GAP         equ 10
COLON_WIDTH         equ 10
DOT_SIZE            equ 5
COLOR_ON            equ 15
COLOR_BG            equ 0

;--------------------------------------------
; Variables para el tiempo
;--------------------------------------------
hours           db 0
minutes         db 0
seconds         db 0
prev_hours      db 0
prev_minutes    db 0
prev_seconds    db 0
display_dirty   db 1    ; Flag para forzar redibujado inicial

; Variables para entrada de teclado
key_pressed     db 0

; Tabla de patrones de 7 segmentos (0-9)
; Bit 0=segmento A, 1=B, 2=C, 3=D, 4=E, 5=F, 6=G
seven_seg_patterns:
    db 0x3F ; 0: ABCDEF
    db 0x06 ; 1: BC
    db 0x5B ; 2: ABDEG
    db 0x4F ; 3: ABCDG
    db 0x66 ; 4: BCFG
    db 0x6D ; 5: ACDFG
    db 0x7D ; 6: ACDEFG
    db 0x07 ; 7: ABC
    db 0x7F ; 8: ABCDEFG
    db 0x6F ; 9: ABCDFG

;--------------------------------------------
; Programa principal
;--------------------------------------------
start:
    ; Modo VGA 13h (320x200, 256 colores)
    mov     ax, 0x0013
    int     10h
    
    call    clear_screen
    call    show_title

main_loop:
    ; Leer hora del sistema
    call    read_system_time
    
    ; Verificar si el tiempo ha cambiado
    call    check_time_changed
    
    ; Solo redibujar si es necesario
    cmp     byte [display_dirty], 0
    je      .skip_display
    
    call    display_7segment_time
    mov     byte [display_dirty], 0
    
.skip_display:
    ; Verificar si se presionó ESC para salir
    call    check_exit_key
    
    call    small_delay
    jmp     main_loop

;--------------------------------------------
; Funciones de tiempo
;--------------------------------------------
read_system_time:
    ; Leer hora del sistema usando BIOS
    mov     ah, 02h
    int     1Ah
    
    ; CH = horas (BCD), CL = minutos (BCD), DH = segundos (BCD)
    ; Convertir de BCD a binario
    mov     al, ch
    call    bcd_to_binary
    mov     [hours], al
    
    mov     al, cl
    call    bcd_to_binary
    mov     [minutes], al
    
    mov     al, dh
    call    bcd_to_binary
    mov     [seconds], al
    
    ret

bcd_to_binary:
    ; Convertir AL de BCD a binario
    push    ax
    and     al, 0x0F        ; Unidades
    mov     bl, al
    pop     ax
    shr     al, 4           ; Decenas
    mov     cl, 10
    mul     cl
    add     al, bl
    ret

check_time_changed:
    ; Verificar si el tiempo ha cambiado
    mov     al, [hours]
    cmp     al, [prev_hours]
    jne     .time_changed
    
    mov     al, [minutes]
    cmp     al, [prev_minutes]
    jne     .time_changed
    
    mov     al, [seconds]
    cmp     al, [prev_seconds]
    jne     .time_changed
    
    ; Si no ha cambiado y no está marcado como sucio, no hacer nada
    cmp     byte [display_dirty], 0
    je      .no_update
    
.time_changed:
    ; Actualizar valores previos
    mov     al, [hours]
    mov     [prev_hours], al
    mov     al, [minutes]
    mov     [prev_minutes], al
    mov     al, [seconds]
    mov     [prev_seconds], al
    
    ; Marcar que necesita actualización
    mov     byte [display_dirty], 1
    
.no_update:
    ret

check_exit_key:
    ; Verificar si hay tecla presionada
    mov     ah, 1
    int     16h
    jz      .no_key
    
    ; Leer tecla
    mov     ah, 0
    int     16h
    
    ; Verificar si es ESC
    cmp     al, 27
    jne     .no_key
    
    ; Salir
    mov     ax, 0x0003
    int     10h
    jmp     $
    
.no_key:
    ret

;--------------------------------------------
; Funciones de display
;--------------------------------------------
clear_screen:
    push    ax
    push    cx
    push    es
    push    di
    mov     ax, 0A000h
    mov     es, ax
    xor     di, di
    mov     cx, 320*200/2
    xor     ax, ax
    rep     stosw
    pop     di
    pop     es
    pop     cx
    pop     ax
    ret

show_title:
    ; Mostrar título
    mov     dh, 5
    mov     dl, 30
    call    set_cursor_pos
    mov     si, title_text
    call    print_string
    
    ; Mostrar instrucciones
    mov     dh, 23
    mov     dl, 25
    call    set_cursor_pos
    mov     si, instructions_text
    call    print_string
    ret

small_delay:
    push    cx
    mov     cx, 0x3FFF
.loop:
    dec     cx
    jnz     .loop
    pop     cx
    ret

;--------------------------------------------
; Funciones de display de 7 segmentos
;--------------------------------------------
display_7segment_time:
    push    ax
    push    bx
    push    cx
    push    dx
    
    ; Limpiar área del reloj antes de redibujar
    call    clear_clock_area
    
    ; Mostrar reloj en formato HH:MM:SS usando 7 segmentos
    mov     dx, CLOCK_X
    
    ; Horas (2 dígitos)
    mov     al, [hours]
    call    display_2digit_7seg
    add     dx, DIGIT_WIDTH * 2 + SEGMENT_GAP
    
    ; Dos puntos
    call    display_colon
    add     dx, COLON_WIDTH + SEGMENT_GAP
    
    ; Minutos (2 dígitos)
    mov     al, [minutes]
    call    display_2digit_7seg
    add     dx, DIGIT_WIDTH * 2 + SEGMENT_GAP
    
    ; Dos puntos
    call    display_colon
    add     dx, COLON_WIDTH + SEGMENT_GAP
    
    ; Segundos (2 dígitos)
    mov     al, [seconds]
    call    display_2digit_7seg
    
    pop     dx
    pop     cx
    pop     bx
    pop     ax
    ret

clear_clock_area:
    ; Limpiar el área donde se dibuja el reloj
    push    ax
    push    bx
    push    cx
    push    dx
    push    si
    
    mov     si, DIGIT_HEIGHT + 20   ; Alto
    mov     bx, CLOCK_Y - 10       ; Y inicial
    
.row_loop:
    mov     cx, 280                ; Ancho del área del reloj
    mov     ax, CLOCK_X - 10       ; X inicial
    
.col_loop:
    call    plot_black_pixel
    inc     ax
    dec     cx
    jnz     .col_loop
    
    inc     bx
    dec     si
    jnz     .row_loop
    
    pop     si
    pop     dx
    pop     cx
    pop     bx
    pop     ax
    ret

display_2digit_7seg:
    ; Mostrar 2 dígitos del valor en AL
    push    ax
    push    dx
    
    ; Separar decenas y unidades
    xor     ah, ah
    mov     bl, 10
    div     bl
    
    ; Mostrar decenas
    push    ax
    call    display_digit_7seg
    add     dx, DIGIT_WIDTH
    pop     ax
    
    ; Mostrar unidades
    mov     al, ah
    call    display_digit_7seg
    
    pop     dx
    pop     ax
    ret

display_digit_7seg:
    ; Mostrar dígito en AL en posición DX, CLOCK_Y
    push    ax
    push    bx
    push    cx
    push    dx
    push    si
    
    ; Obtener patrón del dígito
    xor     ah, ah
    mov     si, ax
    add     si, seven_seg_patterns
    mov     bl, [si]
    
    ; Dibujar los 7 segmentos
    mov     cx, CLOCK_Y
    
    ; Segmento A (horizontal superior)
    test    bl, 0x01
    jz      .skip_a
    push    dx
    push    cx
    add     dx, SEGMENT_GAP
    call    draw_horizontal_segment
    pop     cx
    pop     dx
.skip_a:
    
    ; Segmento B (vertical derecho superior)
    test    bl, 0x02
    jz      .skip_b
    push    dx
    push    cx
    add     dx, SEGMENT_GAP + SEGMENT_WIDTH
    add     cx, SEGMENT_GAP
    call    draw_vertical_segment
    pop     cx
    pop     dx
.skip_b:
    
    ; Segmento C (vertical derecho inferior)
    test    bl, 0x04
    jz      .skip_c
    push    dx
    push    cx
    add     dx, SEGMENT_GAP + SEGMENT_WIDTH
    add     cx, SEGMENT_GAP + SEGMENT_HEIGHT + SEGMENT_GAP
    call    draw_vertical_segment
    pop     cx
    pop     dx
.skip_c:
    
    ; Segmento D (horizontal inferior)
    test    bl, 0x08
    jz      .skip_d
    push    dx
    push    cx
    add     dx, SEGMENT_GAP
    add     cx, SEGMENT_GAP + SEGMENT_HEIGHT + SEGMENT_GAP + SEGMENT_HEIGHT
    call    draw_horizontal_segment
    pop     cx
    pop     dx
.skip_d:
    
    ; Segmento E (vertical izquierdo inferior)
    test    bl, 0x10
    jz      .skip_e
    push    dx
    push    cx
    add     cx, SEGMENT_GAP + SEGMENT_HEIGHT + SEGMENT_GAP
    call    draw_vertical_segment
    pop     cx
    pop     dx
.skip_e:
    
    ; Segmento F (vertical izquierdo superior)
    test    bl, 0x20
    jz      .skip_f
    push    dx
    push    cx
    add     cx, SEGMENT_GAP
    call    draw_vertical_segment
    pop     cx
    pop     dx
.skip_f:
    
    ; Segmento G (horizontal medio)
    test    bl, 0x40
    jz      .skip_g
    push    dx
    push    cx
    add     dx, SEGMENT_GAP
    add     cx, SEGMENT_GAP + SEGMENT_HEIGHT
    call    draw_horizontal_segment
    pop     cx
    pop     dx
.skip_g:
    
    pop     si
    pop     dx
    pop     cx
    pop     bx
    pop     ax
    ret

display_colon:
    ; Dibujar dos puntos en posición DX, CLOCK_Y + offset
    push    ax
    push    bx
    push    cx
    push    dx
    
    ; Punto superior
    mov     ax, dx
    mov     bx, CLOCK_Y + 15
    mov     cx, DOT_SIZE
    call    draw_square
    
    ; Punto inferior
    mov     ax, dx
    mov     bx, CLOCK_Y + 35
    mov     cx, DOT_SIZE
    call    draw_square
    
    pop     dx
    pop     cx
    pop     bx
    pop     ax
    ret

;--------------------------------------------
; Funciones de dibujo primitivas
;--------------------------------------------
draw_horizontal_segment:
    ; Dibujar segmento horizontal en DX, CX
    push    ax
    push    bx
    push    cx
    push    dx
    
    mov     ax, dx
    mov     bx, cx
    mov     cx, SEGMENT_WIDTH
    mov     dx, 4
    call    draw_rectangle
    
    pop     dx
    pop     cx
    pop     bx
    pop     ax
    ret

draw_vertical_segment:
    ; Dibujar segmento vertical en DX, CX
    push    ax
    push    bx
    push    cx
    push    dx
    
    mov     ax, dx
    mov     bx, cx
    mov     cx, 4
    mov     dx, SEGMENT_HEIGHT
    call    draw_rectangle
    
    pop     dx
    pop     cx
    pop     bx
    pop     ax
    ret

draw_rectangle:
    ; Dibujar rectángulo en AX,BX con ancho CX y alto DX
    push    ax
    push    bx
    push    cx
    push    dx
    push    si
    push    di
    
    mov     si, dx
    
.row_loop:
    push    cx
    mov     di, ax
    
.col_loop:
    push    ax
    push    bx
    mov     ax, di
    call    plot_pixel
    pop     bx
    pop     ax
    inc     di
    dec     cx
    jnz     .col_loop
    
    pop     cx
    inc     bx
    dec     si
    jnz     .row_loop
    
    pop     di
    pop     si
    pop     dx
    pop     cx
    pop     bx
    pop     ax
    ret

draw_square:
    ; Dibujar cuadrado en AX,BX con tamaño CX
    push    dx
    mov     dx, cx
    call    draw_rectangle
    pop     dx
    ret

plot_pixel:
    ; Dibujar pixel en AX,BX con color COLOR_ON
    push    ax
    push    bx
    push    cx
    push    dx
    push    es
    push    di
    
    ; Verificar límites
    cmp     ax, 320
    jae     .done
    cmp     bx, 200
    jae     .done
    
    ; Calcular offset en memoria de video: Y * 320 + X
    push    ax
    mov     ax, bx
    mov     cx, 320
    mul     cx
    pop     bx
    add     ax, bx
    mov     di, ax
    
    ; Establecer segmento de video
    mov     ax, 0xA000
    mov     es, ax
    
    ; Dibujar pixel
    mov     al, COLOR_ON
    mov     [es:di], al
    
.done:
    pop     di
    pop     es
    pop     dx
    pop     cx
    pop     bx
    pop     ax
    ret

plot_black_pixel:
    ; Dibujar pixel negro en AX,BX
    push    ax
    push    bx
    push    cx
    push    dx
    push    es
    push    di
    
    ; Verificar límites
    cmp     ax, 320
    jae     .done
    cmp     bx, 200
    jae     .done
    
    ; Calcular offset en memoria de video: Y * 320 + X
    push    ax
    mov     ax, bx
    mov     cx, 320
    mul     cx
    pop     bx
    add     ax, bx
    mov     di, ax
    
    ; Establecer segmento de video
    mov     ax, 0xA000
    mov     es, ax
    
    ; Dibujar pixel negro
    mov     al, COLOR_BG
    mov     [es:di], al
    
.done:
    pop     di
    pop     es
    pop     dx
    pop     cx
    pop     bx
    pop     ax
    ret

;--------------------------------------------
; Funciones de texto
;--------------------------------------------
set_cursor_pos:
    ; Establecer posición del cursor en DH,DL
    push    ax
    push    bx
    mov     ah, 2
    mov     bh, 0
    int     10h
    pop     bx
    pop     ax
    ret

print_string:
    ; Imprimir string apuntado por SI
    push    ax
    push    si
.loop:
    lodsb
    test    al, al
    jz      .done
    call    print_char
    jmp     .loop
.done:
    pop     si
    pop     ax
    ret

print_char:
    push    ax
    push    bx
    mov     ah, 0x0E
    mov     bh, 0
    mov     bl, 15
    int     10h
    pop     bx
    pop     ax
    ret

;--------------------------------------------
; Datos y strings
;--------------------------------------------
title_text          db 'RELOJ DIGITAL - 7 SEGMENTOS', 0
instructions_text   db 'Presiona ESC para salir', 0

;--------------------------------------------
; Padding final
;--------------------------------------------
times (4*512)-($-$$) db 0
