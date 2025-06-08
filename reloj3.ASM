;============================================
; reloj_7segmentos.asm
; Reloj digital con display de 7 segmentos
; Muestra la hora del sistema en formato HH:MM:SS
; Cambia de color cada minuto y reinicia al presionar Enter
;============================================
format binary as 'img'
org 7c00h
;--------------------------------------------
; BOOTSECTOR - Carga el programa principal desde disco
;--------------------------------------------
    mov ah, 0x02      ; usar el BIOS para cargar
    mov al, 0x04      ; cantidad de sectores
    mov ch, 0x00
    mov cl, 0x02      ; a partir del segundo sector lógico (sector 1 en base 0)
    mov dh, 0x00
    mov dl, 0x80      ; del primer disco duro
    mov bx, 0x800     ; y escribir el contenido en 0x800:0
    mov es, bx
    mov bx, 0x0000
load_retry:
    int 0x13
    jc load_retry
    jmp 8000h        ; poner en ejecución el código cargado
times 510-($-$$) db 0
dw 0aa55h
;--------------------------------------------
; PROGRAMA PRINCIPAL - Ejecuta desde 8000h
;--------------------------------------------
org 8000h
;--------------------------------------------
; Configuración de interrupciones del timer
;--------------------------------------------
cli
; Modificaciones a la TVI:
    mov ax, 0
    mov es, ax
    mov ax, timer_interrupt
    mov [es:8*4], ax
    mov [es:8*4+2], cs
sti
;--------------------------------------------
; Constantes
;--------------------------------------------
CLOCK_X             equ 50          ; Cambiar: usar misma posición que cronómetro
CLOCK_Y             equ 50          ; Cambiar: usar misma posición que cronómetro
DIGIT_WIDTH         equ 30          ; Cambiar: mismo que cronómetro
DIGIT_HEIGHT        equ 50          ; Cambiar: mismo que cronómetro
SEGMENT_WIDTH       equ 20          ; Ya correcto: 20 píxeles
SEGMENT_HEIGHT      equ 20          ; Ya correcto: 20 píxeles
SEGMENT_GAP         equ 2           ; Cambiar: usar mismo que cronómetro
COLON_WIDTH         equ 8           ; Cambiar: usar misma posición que cronómetro
DOT_SIZE            equ 4           ; Cambiar: usar mismo que cronómetro (más pequeño)
COLOR_BG            equ 0           ; Negro
COLOR_ON            equ 14          ; Color inicial (amarillo brillante)
;--------------------------------------------
; Variables
;--------------------------------------------
current_hours       db 0
current_minutes     db 0
current_seconds     db 0
prev_minutes        db 0
prev_hours          db 0        ; Agregar variable para horas previas
prev_seconds        db 0        ; Agregar variable para segundos previos
color_index         db 14       
color_on            db 14       
key_pressed         db 0        
display_dirty       db 1        ; Agregar flag para forzar redibujado inicial

; Tabla de patrones de 7 segmentos (0-9)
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
    mov ax, 0x0013
    int 10h
    call clear_screen
    call show_title
main_loop:
    ; Obtener hora del sistema
    call get_system_time
    ; Verificar si los minutos han cambiado
    call check_minute_change
    ; Verificar si el tiempo ha cambiado (anti-parpadeo)
    call check_time_changed
    ; Solo redibujar si es necesario
    cmp byte [display_dirty], 0
    je .skip_display
    call display_7segment_clock
    mov byte [display_dirty], 0
.skip_display:
    ; Verificar si se presionó Enter para reiniciar colores
    mov ah, 1
    int 16h
    jz .no_key
    mov ah, 0
    int 16h
    cmp al, 13      ; Enter (scan code 13)
    je .reset_colors
.no_key:
    call small_delay
    jmp main_loop
.reset_colors:
    mov byte [color_index], 1    ; Cambiar: reiniciar en 1 para evitar negro
    mov byte [color_on], 1       ; Cambiar: actualizar color actual a 1
    mov byte [display_dirty], 1  ; Forzar actualización del display
    jmp main_loop
.exit:
    mov ax, 0x0003
    int 10h
    jmp $           ; Bucle infinito
;--------------------------------------------
; Funciones de tiempo
;--------------------------------------------
get_system_time:
    ; Obtener hora del sistema usando INT 1Ah
    push ax
    push cx
    push dx
    mov ah, 2       ; Función para obtener hora RTC
    int 1Ah
    ; CH = horas (BCD), CL = minutos (BCD), DH = segundos (BCD)
    ; Convertir de BCD a binario
    mov al, ch
    call bcd_to_binary
    mov [current_hours], al
    mov al, cl
    call bcd_to_binary
    mov [current_minutes], al
    mov al, dh
    call bcd_to_binary
    mov [current_seconds], al
    pop dx
    pop cx
    pop ax
    ret
bcd_to_binary:
    ; Convertir AL de BCD a binario
    push ax
    push bx
    mov bl, al
    and al, 0x0F    ; Unidades
    shr bl, 4       ; Decenas
    mov bh, 10
    push ax
    mov al, bl
    mul bh          ; Decenas * 10
    pop bx
    add al, bl      ; + unidades
    pop bx
    mov bl, al
    pop ax
    mov al, bl
    ret
check_time_changed:
    ; Verificar si el tiempo ha cambiado para evitar parpadeo
    mov al, [current_hours]
    cmp al, [prev_hours]
    jne .time_changed
    
    mov al, [current_minutes]
    cmp al, [prev_minutes]
    jne .time_changed
    
    mov al, [current_seconds]
    cmp al, [prev_seconds]
    jne .time_changed
    
    ; Si no ha cambiado y no está marcado como sucio, no hacer nada
    cmp byte [display_dirty], 0
    je .no_update
    
.time_changed:
    ; Actualizar valores previos
    mov al, [current_hours]
    mov [prev_hours], al
    mov al, [current_minutes]
    mov [prev_minutes], al
    mov al, [current_seconds]
    mov [prev_seconds], al
    
    ; Marcar que necesita actualización
    mov byte [display_dirty], 1
    
.no_update:
    ret
check_minute_change:
    ; Verificar si los minutos han cambiado
    mov al, [current_minutes]
    cmp al, [prev_minutes]
    jne .minute_changed
    jmp .no_change
.minute_changed:
    ; Actualizar valor previo se hace en check_time_changed ahora
    ; Incrementar índice de color para rotar por TODOS los 255 colores
    inc byte [color_index]
    ; Si llega a 256 (overflow), volver a 1 (evitar color 0 que es negro)
    cmp byte [color_index], 0
    jne .color_ok
    mov byte [color_index], 1
.color_ok:
    ; Actualizar color_on directamente con el índice
    mov al, [color_index]
    mov [color_on], al
    ; Marcar display como sucio
    mov byte [display_dirty], 1
.no_change:
    ret
;--------------------------------------------
; Interrupción del timer (actualizar cada segundo)
;--------------------------------------------
timer_interrupt:
    pushad
    ; Enviar EOI al PIC
    mov al, 20h
    out 20h, al
    popad
    iret
;--------------------------------------------
; Funciones de display
;--------------------------------------------
clear_screen:
    push ax
    push cx
    push es
    push di
    mov ax, 0A000h
    mov es, ax
    xor di, di
    mov cx, 320*200/2
    xor ax, ax
    rep stosw
    pop di
    pop es
    pop cx
    pop ax
    ret
show_title:
    ; Mostrar título en la parte superior
    mov dh, 2           ; Fila 2
    mov dl, 25          ; Columna centrada
    call set_cursor_pos
    mov si, title_text
    call print_string
    ret
small_delay:
    push cx
    mov cx, 0x0FFF
.loop:
    dec cx
    jnz .loop
    pop cx
    ret
;--------------------------------------------
; Funciones de display de 7 segmentos
;--------------------------------------------
display_7segment_clock:
    push ax
    push bx
    push cx
    push dx
    ; Limpiar área del reloj antes de redibujar
    call clear_clock_area
    ; Mostrar reloj en formato HH:MM:SS usando 7 segmentos
    mov dx, CLOCK_X
    ; Horas (2 dígitos)
    mov al, [current_hours]
    call display_2digit_7seg
    add dx, DIGIT_WIDTH * 2 + SEGMENT_GAP  ; Corregir espaciado
    ; Dos puntos
    call display_colon
    add dx, COLON_WIDTH + SEGMENT_GAP
    ; Minutos (2 dígitos)
    mov al, [current_minutes]
    call display_2digit_7seg
    add dx, DIGIT_WIDTH * 2 + SEGMENT_GAP  ; Corregir espaciado
    ; Dos puntos
    call display_colon
    add dx, COLON_WIDTH + SEGMENT_GAP
    ; Segundos (2 dígitos)
    mov al, [current_seconds]
    call display_2digit_7seg
    pop dx
    pop cx
    pop bx
    pop ax
    ret
clear_clock_area:
    ; Limpiar el área donde se dibuja el reloj
    push ax
    push bx
    push cx
    push dx
    push si
    mov si, DIGIT_HEIGHT + 20   ; Alto
    mov bx, CLOCK_Y - 10       ; Y inicial
.row_loop:
    mov cx, 280                ; Ancho del área del reloj
    mov ax, CLOCK_X - 10       ; X inicial
.col_loop:
    call plot_black_pixel
    inc ax
    dec cx
    jnz .col_loop
    inc bx
    dec si
    jnz .row_loop
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret
display_2digit_7seg:
    ; Mostrar 2 dígitos del valor en AL
    push ax
    push dx
    ; Separar decenas y unidades
    xor ah, ah
    mov bl, 10
    div bl
    ; Mostrar decenas
    push ax
    call display_digit_7seg
    add dx, DIGIT_WIDTH + SEGMENT_GAP      ; Corregir espaciado entre dígitos
    pop ax
    ; Mostrar unidades
    mov al, ah
    call display_digit_7seg
    pop dx
    pop ax
    ret
display_digit_7seg:
    ; Mostrar dígito en AL en posición DX, CLOCK_Y
    push ax
    push bx
    push cx
    push dx
    push si
    ; Obtener patrón del dígito
    xor ah, ah
    mov si, ax
    add si, seven_seg_patterns
    mov bl, [si]
    ; Dibujar los 7 segmentos
    mov cx, CLOCK_Y
    ; Segmento A (horizontal superior)
    test bl, 0x01
    jz .skip_a
    push dx
    push cx
    add dx, SEGMENT_GAP
    call draw_horizontal_segment
    pop cx
    pop dx
.skip_a:
    ; Segmento B (vertical derecho superior)
    test bl, 0x02
    jz .skip_b
    push dx
    push cx
    add dx, SEGMENT_GAP + SEGMENT_WIDTH
    add cx, SEGMENT_GAP
    call draw_vertical_segment
    pop cx
    pop dx
.skip_b:
    ; Segmento C (vertical derecho inferior)
    test bl, 0x04
    jz .skip_c
    push dx
    push cx
    add dx, SEGMENT_GAP + SEGMENT_WIDTH
    add cx, SEGMENT_GAP + SEGMENT_HEIGHT + SEGMENT_GAP
    call draw_vertical_segment
    pop cx
    pop dx
.skip_c:
    ; Segmento D (horizontal inferior)
    test bl, 0x08
    jz .skip_d
    push dx
    push cx
    add dx, SEGMENT_GAP
    add cx, SEGMENT_GAP + SEGMENT_HEIGHT + SEGMENT_GAP + SEGMENT_HEIGHT
    call draw_horizontal_segment
    pop cx
    pop dx
.skip_d:
    ; Segmento E (vertical izquierdo inferior)
    test bl, 0x10
    jz .skip_e
    push dx
    push cx
    add cx, SEGMENT_GAP + SEGMENT_HEIGHT + SEGMENT_GAP
    call draw_vertical_segment
    pop cx
    pop dx
.skip_e:
    ; Segmento F (vertical izquierdo superior)
    test bl, 0x20
    jz .skip_f
    push dx
    push cx
    add cx, SEGMENT_GAP
    call draw_vertical_segment
    pop cx
    pop dx
.skip_f:
    ; Segmento G (horizontal medio)
    test bl, 0x40
    jz .skip_g
    push dx
    push cx
    add dx, SEGMENT_GAP
    add cx, SEGMENT_GAP + SEGMENT_HEIGHT
    call draw_horizontal_segment
    pop cx
    pop dx
.skip_g:
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret
draw_horizontal_segment:
    ; Dibujar segmento horizontal como en cronómetro
    push ax
    push bx
    push cx
    push dx
    
    mov ax, dx
    mov bx, cx
    mov cx, SEGMENT_WIDTH   ; Ancho = 20
    mov dx, 4               ; Cambiar: altura = 4 como cronómetro
    call draw_rectangle
    
    pop dx
    pop cx
    pop bx
    pop ax
    ret
draw_vertical_segment:
    ; Dibujar segmento vertical como en cronómetro
    push ax
    push bx
    push cx
    push dx
    
    mov ax, dx
    mov bx, cx
    mov cx, 4               ; Cambiar: ancho = 4 como cronómetro
    mov dx, SEGMENT_HEIGHT  ; altura = 20
    call draw_rectangle
    
    pop dx
    pop cx
    pop bx
    pop ax
    ret
display_colon:
    ; Dibujar dos puntos como en cronómetro
    push ax
    push bx
    push cx
    push dx
    
    ; Punto superior
    mov ax, dx
    mov bx, CLOCK_Y + 20    ; Cambiar: usar mismo offset que cronómetro
    mov cx, DOT_SIZE        ; 4x4 píxeles
    call draw_square
    
    ; Punto inferior
    mov ax, dx
    mov bx, CLOCK_Y + 40    ; Cambiar: usar mismo offset que cronómetro
    mov cx, DOT_SIZE        ; 4x4 píxeles
    call draw_square
    
    pop dx
    pop cx
    pop bx
    pop ax
    ret
draw_rectangle:
    ; Dibujar rectángulo en AX,BX con ancho CX y alto DX
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    mov si, dx              ; Guardar altura
.row_loop:
    push cx                  ; Guardar ancho
    mov di, ax              ; Posición X inicial
.col_loop:
    push ax
    push bx
    mov ax, di
    call plot_pixel
    pop bx
    pop ax
    inc di
    dec cx
    jnz .col_loop
    pop cx                  ; Restaurar ancho
    inc bx                  ; Siguiente fila
    dec si
    jnz .row_loop
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret
draw_square:
    ; Dibujar cuadrado en AX,BX con tamaño CX
    push dx
    mov dx, cx
    call draw_rectangle
    pop dx
    ret
plot_pixel:
    ; Dibujar pixel en AX,BX con color COLOR_ON
    push ax
    push bx
    push cx
    push dx
    push es
    push di
    ; Verificar límites
    cmp ax, 320
    jae .done
    cmp bx, 200
    jae .done
    ; Calcular offset en memoria de video: Y * 320 + X
    push ax                  ; Guardar X
    mov ax, bx              ; Y en AX
    mov cx, 320
    mul cx                  ; Y * 320
    pop bx                  ; Restaurar X en BX
    add ax, bx              ; Y * 320 + X
    mov di, ax
    ; Establecer segmento de video
    mov ax, 0xA000
    mov es, ax
    ; Dibujar pixel
    mov al, [color_on]
    mov [es:di], al
.done:
    pop di
    pop es
    pop dx
    pop cx
    pop bx
    pop ax
    ret
plot_black_pixel:
    ; Dibujar pixel negro en AX,BX
    push ax
    push bx
    push cx
    push dx
    push es
    push di
    ; Verificar límites
    cmp ax, 320
    jae .done
    cmp bx, 200
    jae .done
    ; Calcular offset en memoria de video: Y * 320 + X
    push ax                  ; Guardar X
    mov ax, bx              ; Y en AX
    mov cx, 320
    mul cx                  ; Y * 320
    pop bx                  ; Restaurar X en BX
    add ax, bx              ; Y * 320 + X
    mov di, ax
    ; Establecer segmento de video
    mov ax, 0xA000
    mov es, ax
    ; Dibujar pixel negro
    mov al, COLOR_BG
    mov [es:di], al
.done:
    pop di
    pop es
    pop dx
    pop cx
    pop bx
    pop ax
    ret
;--------------------------------------------
; Funciones de texto
;--------------------------------------------
set_cursor_pos:
    ; Establecer posición del cursor en DH,DL
    push ax
    push bx
    mov ah, 2
    mov bh, 0
    int 10h
    pop bx
    pop ax
    ret
print_string:
    ; Imprimir string apuntado por SI
    push ax
    push si
.loop:
    lodsb
    test al, al
    jz .done
    call print_char
    jmp .loop
.done:
    pop si
    pop ax
    ret
print_char:
    push ax
    push bx
    mov ah, 0x0E        ; Teletype output
    mov bh, 0           ; Page 0
    mov bl, 15          ; White color
    int 10h
    pop bx
    pop ax
    ret
;--------------------------------------------
; Datos y strings
;--------------------------------------------
title_text          db 'RELOJ DIGITAL - 7 SEGMENTOS', 0
;--------------------------------------------
; Padding final
;--------------------------------------------
times (4*512)-($-$$) db 0 ; 4 sectores