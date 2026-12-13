; ORBIT | GP-chan   -   Windows x64 / pure MASM / no external media
; Source clip: https://www.youtube.com/watch?v=vH5VK41gyJc
; Open the x64 Native Tools Command Prompt for VS 2022. Use UTF-8 without BOM.
; ml64 /nologo /c /FoOrbit.obj Orbit.asm
; link /nologo /subsystem:windows /entry:start /Brepro /out:Orbit.exe Orbit.obj
; /DMINI=1 or /DHIFI=1 on the ml64 command selects a different resolution.
; /check runs silent rendering, seek and audio tests. /cycle plays one silent loop.
; Exit codes: 0 success, 11 render or resource failure, 41 audio device, 42 clock.
; Source guide: leadScore => note chart. PlayNote / Render => stereo synthesizer.
; Codec => context-based range decoder. DrawFrame => 1600 samples per video frame.
; packedClip => compressed timeline and indexed images, below the main code.
; This is a local player. The clip, composition and character art belong to their creators.
option casemap:none
includelib kernel32.lib
includelib user32.lib
includelib gdi32.lib
includelib winmm.lib
includelib shell32.lib
ifdef HIFI
 RESO equ 216
 COLORS equ 16
elseifdef MINI
 RESO equ 27
 COLORS equ 16
else
 RESO equ 54
 COLORS equ 16
endif
public start
extrn GetModuleHandleA:proc,ExitProcess:proc,GetCommandLineA:proc,lstrlenA:proc,lstrcmpiA:proc
extrn RegisterClassExA:proc,LoadCursorA:proc,LoadIconA:proc,CreateWindowExA:proc,DefWindowProcA:proc
extrn DestroyWindow:proc,PostQuitMessage:proc,TranslateMessage:proc,DispatchMessageA:proc,GetMessageA:proc
extrn SetTimer:proc,KillTimer:proc,ShowWindow:proc,GetWindowRect:proc,SetCapture:proc,ReleaseCapture:proc
extrn SetProcessDPIAware:proc,SystemParametersInfoA:proc,MessageBoxA:proc,FindWindowA:proc,FindWindowW:proc
extrn RegisterWindowMessageA:proc,GetMenuItemCount:proc
.data
if RESO eq 216
winClass db 'GPChanOrbit64_detail',0
elseif RESO eq 54
winClass db 'GPChanOrbit64_classic',0
else
winClass db 'GPChanOrbit64_mini',0
endif
if RESO eq 216
caption db 'ORBIT | GP-chan - Clear',0
elseif RESO eq 27
caption db 'ORBIT | GP-chan - Mini',0
else
caption db 'ORBIT | GP-chan - Classic',0
endif
buddy dw 'B','i','t','T','o','w','e','r',' ',0b7h,' ','T','3','0','0','0',' ','Q','u','i','e','t',0
shellRestart db 'TaskbarCreated',0
errorText db 'Unable to prepare the embedded clip or the output window.',0
checkFlag db '/check',0
cycleFlag db '/cycle',0
.data?
hInst dq ?
hwnd dq ?
appIcon dq ?
wc db 80 dup(?)
msg db 48 dup(?)
workArea dd 4 dup(?)
windowRect dd 4 dup(?)
friendRect dd 4 dup(?)
dragXY dd 2 dup(?)
dragging dd ?
playHead dd ?
trayAdded dd ?
restartID dd ?
testing dd ?
ready dd ?
passed dd ?
.code
; Stereo pulse/triangle/noise synthesizer. No samples, MIDI driver or CRT.
; ORBIT / 128 BPM, sixteen sixteenths to a bar.
; c d e f g a b C D E = C4 D4 Eb4 F4 G4 Ab4 Bb4 C5 D5 Eb5
; B = Bb3, A = A4, '-' holds the note, '.' rests.
bar16 macro v1,v2,v3,v4
 local beginbar
beginbar label byte
 db v1,v2,v3,v4
 if ($-beginbar) ne 16
 .err
 endif
endm
.data
leadScore label byte
; A
 bar16 'c-e-','e-d-','e-d-','c-f-'
 bar16 '--f-','g---','-...','c-e-'
 bar16 'c-e-','e-c-','e-d-','c-f-'
 bar16 '--e-','---.','....','c-e-'
 bar16 'c-e-','e-c-','e-e-','c-f-'
 bar16 '--f-','g-..','c-A-','b---'
 bar16 '----','e---','f-g-','f-g-'
 bar16 'f---','--..','..g-','f-g-'
; B
 bar16 'c---','B---','B-A-','b---'
 bar16 'f-f-','e-f-','..g-','f-g-'
 bar16 'B-B-','B-B-','B-A-','b---'
 bar16 'g-g-','g-g-','..g-','b-g-'
 bar16 'd-c-','e-e-','..g-','b-g-'
 bar16 'e-c-','e-f-','..e-','f-g-'
 bar16 'a-b-','C-D-','E-g-','f-e-'
 bar16 'g-g-','g-f-','..g-','g-g-'
 bar16 'c-B-','B-B-','B-A-','b---'
 bar16 'f-f-','f-f-','..g-','f-g-'
 bar16 'B-B-','B-B-','B-A-','b---'
 bar16 'g-g-','g-g-','..g-','b-g-'
 bar16 'e-c-','e-e-','..g-','b-g-'
 bar16 'e-c-','e-B-','B-A-','b-B-'
 bar16 'f-f-','f-e-','----','----'
 bar16 '--..','....','....','....'
; Instrumental
 db 256 dup('.')
; A2
 bar16 'c-e-','e-c-','e-d-','c-f-'
 bar16 '--f-','g---','-...','c-e-'
 bar16 'c-e-','e-c-','e-d-','c-f-'
 bar16 '--e-','---.','....','c-e-'
 bar16 'c-e-','e-c-','e-d-','c-f-'
 bar16 '--f-','g-..','..c-','b-e-'
 bar16 'e-e-','..f-','--e-','g-g-'
 bar16 'f---','----','..g-','f-g-'
; B2
 bar16 'c---','B-B-','B-A-','b---'
 bar16 'f-f-','f-f-','..g-','f-g-'
 bar16 'B-B-','B-B-','B-A-','b-B-'
 bar16 'g-g-','g-g-','..g-','b-g-'
 bar16 'd-c-','e-e-','..g-','b-g-'
 bar16 'e-c-','e-f-','..e-','..e-'
 bar16 'g-g-','g-f-','--e-','f-e-'
 bar16 'g-g-','g-f-','..g-','g-g-'
 bar16 'c-B-','B-B-','B-A-','b-g-'
 bar16 'f-f-','e-e-','..g-','f-g-'
 bar16 'B-B-','B-B-','B-A-','b---'
 bar16 'g-g-','g-g-','..g-','b-g-'
 bar16 'e-c-','e-e-','..g-','b-g-'
 bar16 'e-c-','e-B-','B-A-','b-B-'
 bar16 'f-f-','f-e-','----','----'
 bar16 '--..','....','....','....'
; Break and coda
 db 144 dup('.')
 bar16 '....','....','..g-','f-g-'
 bar16 'c-..','c---','--b-','----'
 bar16 '--g-','.f--','e---','--f-'
 bar16 'e-f-','--..','....','....'
 db 0
if ($-leadScore) ne 1233
.err
endif
; Chord roots and voicings measured from the instrumental hooks.
chords db 0,0,1,1,2,2,3,3
 db 2,3,4,1,2,3,4,1, 2,3,4,1,2,3,0,0
 db 2,3,4,1,2,3,0,0, 2,3,4,1,2,3,0,0
 db 0,0,1,1,2,2,3,3
 db 2,3,4,1,2,3,4,1, 2,3,4,1,2,3,0,0
 db 0,0,1,1,2,2,3,3, 0,0,1,1,2
; root / fifth / third / upper fifth
notes4 db 39,46,55,58, 36,43,51,55, 32,39,48,51, 34,41,50,53, 31,38,46,50
; Original synth hits, root and fifth in open octaves
stabs db 51,58,63, 48,55,67, 44,51,63, 46,53,65, 43,50,62
; All lead notes use patch 0. Preserve a single melodic voice across phrases.
letterMap db 69,58,72,74,75,0,0
 db 25 dup(0)
 db 68,70,60,62,63,65,67

ifndef CHUNKLEN
 CHUNKLEN equ 23040
endif
RINGSIZE equ CHUNKLEN+32
RATE equ 48000
NSAMPLES equ 6979200
SLICE equ 5625
BARLEN equ 90000
PICKUP equ 56250
.data
a440 real8 440.0
stepRatio real8 1.0594630943592952646
phaseScale real8 89478.485333333333
unitWave real8 32767.0
tablSize dd 1024
; lead 1, lead 2, bass, pluck, chord, high, kick, snare, closed, open, riser, speaker, arp
peakAmp dd 5600,5100,7600,3830,2390,2510,12500,6150,1540,2050,1950,4600,2700
levelAmp dd 3630,3160,4140,590,100,110,80,0,0,0,920,3500,230
decShift db 12,12,12,11,11,11,12,11,9,11,12,12,11
leftGain dd 230,204,244,256,192,112,256,256,166,240,180,256,240
rightGain dd 230,256,244,206,216,256,256,256,246,164,216,256,184
.data?
align 16
freq dd 128 dup(?)
sinLut dd 1024 dup(?)
randomSeed dd ?
curve dd ?
sustain dd ?
envShift dd ?
panL dd ?
panR dd ?
tempNote dd ?
chunkStart dd ?
chunkEnd dd ?
mixL dd RINGSIZE dup(?)
mixR dd RINGSIZE dup(?)
speaker dw RINGSIZE dup(?)
stereo dd RINGSIZE dup(?)
.code
; rcx sample offset, edx gate length, r8 note, r9 instrument
PlayNote proc
 push rbx
 push rbp
 push rsi
 push rdi
 push r12
 push r13
 push r14
 push r15
 cmp ecx,chunkEnd
 jae endNote
 lea eax,[rcx+rdx+5*SLICE]
 cmp eax,chunkStart
 jbe endNote
 mov edi,ecx
 imul eax,edi,214013
 add eax,2531011
 mov randomSeed,eax
 cmp edi,NSAMPLES
 jae endNote
 mov esi,edx
 lea eax,[rdi+rsi]
 cmp eax,NSAMPLES
 jbe gateok
 mov esi,NSAMPLES
 sub esi,edi
gateok:
 lea rax,freq
 mov r14d,[rax+r8*4]
 mov r15d,r9d
 lea rax,peakAmp
 mov ebp,[rax+r15*4]
 shl ebp,16
 lea rax,levelAmp
 mov eax,[rax+r15*4]
 shl eax,16
 mov sustain,eax
 lea rax,decShift
 movzx eax,byte ptr [rax+r15]
 mov envShift,eax
 lea rax,leftGain
 mov eax,[rax+r15*4]
 mov panL,eax
 lea rax,rightGain
 mov eax,[rax+r15*4]
 mov panR,eax
 mov curve,13500000
 xor ebx,ebx
 xor r12d,r12d
 xor r13d,r13d
 lea r10,sinLut
pixel:
 mov eax,r14d
 cmp r15d,1
 ja noVib
 cmp ebx,1080
 jae stable
 ; Short upward scoop into the lead pulse.
 mov edx,1080
 sub edx,ebx
 imul rdx,rax
 shr rdx,14
 sub eax,edx
stable:
 cmp ebx,6700
 jb noVib
 imul edx,ebx,115
 shr edx,10
 and edx,1023
 ; Signed modulation is essential on the negative half of the LFO.
 movsxd rdx,dword ptr [r10+rdx*4]
 imul rdx,rax
 sar rdx,22
 add eax,edx
noVib:
 cmp r15d,6
 jb phaseSet
 cmp r15d,7
 ja phaseSet
 mov ecx,curve
 add eax,ecx
 shr ecx,9
 sub curve,ecx
phaseSet:
 add r12d,eax
 mov eax,r12d
 sar eax,16
 cdq
 xor eax,edx
 sub eax,edx
 lea ecx,[rax*2-32768]
 ; ecx now triangle
 mov edx,r12d
 shr edx,22
 mov eax,[r10+rdx*4]
 cmp r15d,2
 je lowTone
 cmp r15d,6
 je sampleReady
 cmp r15d,7
 jb tonal
 cmp r15d,10
 ja tonal
 ; LCG, then a simple differentiator for the cymbals
 imul edx,randomSeed,1664525
 add edx,1013904223
 mov randomSeed,edx
 sar edx,16
 cmp r15d,7
 jne hiss
 sar eax,1
 add eax,edx
 jmp sampleReady
hiss:
 mov eax,edx
 sar r13d,1
 sub eax,r13d
 mov r13d,edx
 cmp r15d,10
 jne sampleReady
 mov ecx,ebx
 shr ecx,7
 cmp ecx,256
 jbe riseup
 mov ecx,256
riseup:
 imul eax,ecx
 sar eax,8
 jmp sampleReady
lowTone:
 lea eax,[rax+rcx*2]
 sar eax,2
 jmp sampleReady
tonal:
 ; Short-duty lead. Square and triangle are reserved for the accompaniment.
 test r12d,r12d
 mov edx,26500
 jns positive
 neg edx
positive:
 cmp r15d,11
 je pure
 cmp r15d,0
 je pulse25
 cmp r15d,4
 je pulse25
 cmp r15d,12
 je pulse25
 imul edx,edx,3
 add edx,eax
 sar edx,2
 jmp filterTone
pulse25:
 mov edx,-12100
 cmp r12d,40000000h
 jae shortPulse
 mov edx,36300
shortPulse:
 ; A parallel triangle softens the edges.
 sub edx,ecx
 sar edx,1
 jmp filterTone
pure:
 mov eax,edx
 jmp sampleReady
filterTone:
 sub edx,r13d
 sar edx,2
 add r13d,edx
 mov eax,r13d
sampleReady:
 mov edx,ebp
 shr edx,16
 cmp ebx,128
 jae pastAttack
 imul edx,ebx
 shr edx,7
pastAttack:
 mov ecx,esi
 sub ecx,ebx
 cmp ecx,512
 jae pastRelease
 imul edx,ecx
 shr edx,9
pastRelease:
 imul eax,edx
 sar eax,15
 mov edx,ebp
 sub edx,sustain
 mov ecx,envShift
 sar edx,cl
 sub ebp,edx
 mov r11d,edi
 sub r11d,chunkStart
 cmp r15d,11
 jne toStereo
 test r11d,r11d
 js advance
 lea rdx,speaker
 mov [rdx+r11*2],ax
 jmp advance
toStereo:
 mov edx,eax
 imul eax,panL
 imul edx,panR
 sar eax,8
 sar edx,8
 lea rcx,mixL
 lea r8,mixR
 test r11d,r11d
 js beforeNote
 add [rcx+r11*4],eax
 add [r8+r11*4],edx
beforeNote:
 cmp r15d,1
 ja advance
 cmp edi,NSAMPLES-SLICE*5
 jae advance
 sar eax,3
 sar edx,3
 add r11d,SLICE*3
 cmp r11d,RINGSIZE
 jae echo2
 add [r8+r11*4],eax
echo2:
 add r11d,SLICE*2
 cmp r11d,RINGSIZE
 jae advance
 add [rcx+r11*4],edx
advance:
 inc edi
 cmp edi,chunkEnd
 jae endNote
 inc ebx
 cmp ebx,esi
 jb pixel
endNote:
 pop r15
 pop r14
 pop r13
 pop r12
 pop rdi
 pop rsi
 pop rbp
 pop rbx
 ret
PlayNote endp

note macro tim, gate, midi, patchID
 lea ecx,[rdi+tim]
 mov edx,gate
 mov r8d,midi
 mov r9d,patchID
 call PlayNote
endm
Synth proc
 push rbx
 push rbp
 push rsi
 push rdi
 push r12
 push r13
 push r14
 push r15
 sub rsp,40
 mov ebx,69
 lea rsi,freq
 fld a440
 fmul phaseScale
upper:
 fist dword ptr [rsi+rbx*4]
 fmul stepRatio
 inc ebx
 cmp ebx,128
 jb upper
 fstp st(0)
 fld a440
 fmul phaseScale
 mov ebx,68
lower:
 fdiv stepRatio
 fist dword ptr [rsi+rbx*4]
 dec ebx
 jns lower
 fstp st(0)
 lea rsi,sinLut
 xor ebx,ebx
sinloop:
 mov tempNote,ebx
 fldpi
 fadd st(0),st(0)
 fimul tempNote
 fidiv tablSize
 fsin
 fmul unitWave
 fistp dword ptr [rsi+rbx*4]
 inc ebx
 cmp ebx,1024
 jb sinloop
 mov eax,1
 add rsp,40
 pop r15
 pop r14
 pop r13
 pop r12
 pop rdi
 pop rsi
 pop rbp
 pop rbx
 ret
Synth endp
; Render a sliding 480 ms window of both timbres. A guard of 32
; samples reestablishes the filter history even after an arbitrary seek.
Render proc
 push rbx
 push rbp
 push rsi
 push rdi
 push r12
 push r13
 push r14
 push r15
 sub rsp,40
 lea eax,[rcx+CHUNKLEN]
 mov edx,NSAMPLES
 cmp eax,edx
 cmova eax,edx
 mov chunkEnd,eax
 xor edx,edx
 sub ecx,32
 cmovb ecx,edx
 mov chunkStart,ecx
 lea rdi,mixL
 mov ecx,RINGSIZE*10/4
 xor eax,eax
 rep stosd
 xor edi,edi
 note 0,SLICE*6,48,10
 note SLICE*4,9100,31,6
 note SLICE*4,7070,42,7
 note SLICE*4,4600,46,3
 note SLICE*4,6800,58,4
 note SLICE*6,6700,53,4
 note SLICE*6,6400,65,5
 note SLICE*6,5100,65,11
 xor ebx,ebx
 lea rsi,leadScore
melody:
 movzx eax,byte ptr [rsi+rbx]
 test al,al
 jz rhythm
 cmp al,'A'
 jb stepMel
 sub eax,'A'
 lea rcx,letterMap
 movzx r12d,byte ptr [rcx+rax]
 imul edi,ebx,SLICE
 add edi,PICKUP
 lea ecx,[rbx+1]
duration:
 cmp byte ptr [rsi+rcx],'-'
 jne lengthKnown
 inc ecx
 jmp duration
lengthKnown:
 sub ecx,ebx
 imul r13d,ecx,SLICE
 sub r13d,610
 note 0,r13d,r12d,0
 note 0,r13d,r12d,11
stepMel:
 inc ebx
 jmp melody
rhythm:
 xor ebx,ebx
barloop:
 lea rax,chords
 movzx eax,byte ptr [rax+rbx]
 lea r12,notes4
 lea r12,[r12+rax*4]
 lea r13,stabs
 lea eax,[rax+rax*2]
 add r13,rax
 xor ebp,ebp
 cmp ebx,24
 jb shortBreak
 cmp ebx,40
 jb isBreak
 cmp ebx,64
 jb shortBreak
 cmp ebx,73
 jae shortBreak
isBreak:
 mov ebp,1
shortBreak:
 xor esi,esi
tickLoop:
 imul edi,ebx,BARLEN
 imul eax,esi,SLICE
 lea edi,[rdi+rax+PICKUP]
 mov r14d,esi
 and r14d,3
 jnz offbeat
 mov eax,ebx
 and eax,7
 cmp eax,7
 jne kick
 cmp esi,8
 je offbeat
kick:
 note 0,10100,31,6
 test esi,4
 jz offbeat
 note 40,6510,43,7
offbeat:
 cmp r14d,2
 jne shortHat
 note 0,5270,84,9
 movzx r15d,byte ptr [r12]
 note 0,10450,r15d,2
 jmp hook
shortHat:
 test esi,1
 jz hat
 test ebp,ebp
 jz hook
 cmp esi,15
 je hat
 cmp esi,9
 jne hook
hat:
 note 0,1980,84,8
hook:
 mov eax,1445h
 bt eax,esi
 jnc arp
 movzx r15d,byte ptr [r13]
 note 0,8300,r15d,3
 movzx r15d,byte ptr [r13+1]
 note 60,6880,r15d,4
 movzx r15d,byte ptr [r13+2]
 note 130,6400,r15d,5
 test ebp,ebp
 jz arp
 note 0,5150,r15d,11
arp:
 test ebp,ebp
 jz fillup
 test esi,1
 jz fillup
 mov eax,esi
 shr eax,1
 and eax,3
 cmp eax,3
 jne arpNote
 mov eax,1
arpNote:
 movzx r15d,byte ptr [r12+rax]
 add r15d,24
 note 0,4430,r15d,12
 cmp esi,5
 je arpSpk
 cmp esi,9
 je arpSpk
 cmp esi,15
 jne fillup
arpSpk:
 note 0,4420,r15d,11
fillup:
 mov eax,ebx
 and eax,7
 cmp eax,7
 jne tickNext
 cmp esi,10
 jne filllast
 note 0,8110,31,6
 note 0,SLICE*6,70,10
filllast:
 cmp esi,14
 jne tickNext
 note 0,7100,31,6
tickNext:
 inc esi
 cmp esi,16
 jb tickLoop
 inc ebx
 cmp ebx,77
 jb barloop
 ; Soft low pass, then a short loop fade.
 lea rsi,mixL
 lea rdi,mixR
 lea r12,stereo
 mov r13d,chunkStart
 xor ebx,ebx
 xor r8d,r8d
 xor r9d,r9d
reduceMix:
 mov eax,[rsi+rbx*4]
 mov edx,[rdi+rbx*4]
 mov ecx,eax
 mov r10d,edx
 add eax,r8d
 add edx,r9d
 sar eax,1
 sar edx,1
 mov r8d,ecx
 mov r9d,r10d
 cmp r13d,NSAMPLES-4800
 jb packMix
 mov ecx,NSAMPLES
 sub ecx,r13d
 imul ecx,ecx,14
 imul eax,ecx
 imul edx,ecx
 sar eax,16
 sar edx,16
packMix:
 movd xmm0,eax
 movd xmm1,edx
 punpckldq xmm0,xmm1
 packssdw xmm0,xmm0
 movd dword ptr [r12+rbx*4],xmm0
 inc ebx
 inc r13d
 cmp r13d,chunkEnd
 jb reduceMix
 ; Smooth with eight two-tap stages. Rounding alternates each pass.
 ; Bipolar PCM is biased for the unsigned vector average.
 lea r14,speaker
 mov r15d,8
 pcmpeqw xmm5,xmm5
 movdqa xmm4,xmm5
 psllw xmm4,15
lowPass:
 mov ecx,ebx
smoothStep:
 dec ecx
 jz nextPass
 movd xmm0,dword ptr [r12+rcx*4-4]
 movd xmm1,dword ptr [r12+rcx*4]
 pinsrw xmm0,word ptr [r14+rcx*2-2],2
 pinsrw xmm1,word ptr [r14+rcx*2],2
 pxor xmm0,xmm4
 pxor xmm1,xmm4
 pavgw xmm0,xmm1
 pxor xmm0,xmm4
 movd dword ptr [r12+rcx*4],xmm0
 pextrw eax,xmm0,2
 mov [r14+rcx*2],ax
 jmp smoothStep
nextPass:
 pxor xmm4,xmm5
 dec r15d
 jnz lowPass
 add rsp,40
 pop r15
 pop r14
 pop r13
 pop r12
 pop rdi
 pop rsi
 pop rbp
 pop rbx
 ret
Render endp


; Locked palette. Zero is transparent. The final entry is
; premultiplied half-coverage contour ink for the large display.
.data
palette dd 0,0ff211932h,0ff39314dh,0ff5d5573h
 dd 0ff9b90b0h,0ffc7c0deh,0ffe7e5f7h,0fffffbffh
 dd 0ffffe0c9h,0ffff9c99h,0ff275b96h,0ff24b6f6h
 dd 0ff91edffh,0ffffbaa3h,0ff7a7090h,080110d19h
.code

; Shared order-adaptive range codec. Build with ENCODE for the packer.
; RCX = unpacked block with RESO+2 prefix zeros, RDX = packed block,
; R8 = one past the end of packed storage. Returns length or zero.
; Each prefix learns P(0) from increasingly specific spatial contexts.
if COLORS le 16
 NODES equ 16
else
 NODES equ 32
endif
PACKLEN equ 4362*2+78*RESO*RESO
.data?
align 16
coarse dd 2*128*128 dup(?)
fine dd 2*NODES*NODES*NODES dup(?)
detail dd 2*65536 dup(?)
cursorEnd dq ?
rawEnd dq ?
rawImg dq ?
baseOut dq ?
limit1 dd ?
limit2 dd ?
.code
estimate macro base_,weight_
 mov edx,dword ptr [base_]
 mov ecx,dword ptr [base_+4]
 add ecx,edx
 add ecx,weight_
 imul eax,eax,weight_
 shl edx,10
 add eax,edx
 xor edx,edx
 div ecx
endm
Codec proc
 push rbx
 push rbp
 push rsi
 push rdi
 push r12
 push r13
 push r14
 push r15
 mov rsi,rcx
 mov rdi,rdx
 mov cursorEnd,r8
 mov baseOut,rdx
 lea rax,[rcx+4362*2]
 mov rawImg,rax
 lea rax,[rcx+PACKLEN]
 mov rawEnd,rax
 xor r12d,r12d
 mov r13d,-1
 xor r14d,r14d
ifndef ENCODE
 mov r14d,[rdi]
 bswap r14d
 add rdi,4
endif
symbol:
 mov ebp,1
 cmp rsi,rawImg
 jae imageCtx
 ; Timeline: use previous pose, including repetitions.
 movzx r8d,byte ptr [rsi-2]
 shl r8d,7
 lea rax,coarse
 lea r8,[rax+r8*8]
 mov limit1,128
 mov limit2,64
 jmp bitStep
imageCtx:
 movzx eax,byte ptr [rsi-1]
 movzx edx,byte ptr [rsi-RESO]
 mov r8d,eax
 shl r8d,7
 lea rcx,coarse
 lea r8,[rcx+r8*8]
 imul r9d,eax,NODES
 add r9d,edx
 imul r9d,r9d,NODES
 lea rcx,fine
 lea r9,[rcx+r9*8]
 ; Distinguish flat areas, turns, edges and diagonal continuations.
 xor r10d,r10d
 cmp [rsi-RESO-1],dl
 sete r10b
 cmp [rsi-RESO+1],dl
 sete cl
 movzx ecx,cl
 lea r10d,[rcx+r10*2]
 cmp [rsi-2],al
 sete cl
 movzx ecx,cl
 lea r10d,[rcx+r10*2]
 imul r10d,r10d,NODES
 add r10d,eax
 imul r10d,r10d,NODES
 add r10d,edx
 imul r10d,r10d,NODES
 and r10d,65535
 lea rcx,detail
 lea r10,[rcx+r10*8]
 mov limit1,NODES
 mov limit2,NODES/2
bitStep:
 lea rbx,[r8+rbp*8]
 mov eax,512
 estimate rbx,1
 cmp rsi,rawImg
 jb calcSplit
 lea r11,[r9+rbp*8]
 estimate r11,5
 lea r11,[r10+rbp*8]
 estimate r11,12
calcSplit:
 ; Keep both branches possible even for a long uniform run.
 test eax,eax
 jnz nonzero
 inc eax
nonzero:
 mov edx,r13d
 sub edx,r12d
 imul rax,rdx
 shr rax,10
 add eax,r12d
 xor r15d,r15d
ifdef ENCODE
 movzx edx,byte ptr [rsi]
 test edx,limit2
 jz bitZero
else
 cmp r14d,eax
 jbe bitZero
endif
 inc r15d
 lea r12d,[rax+1]
 jmp adapt
bitZero:
 mov r13d,eax
adapt:
 inc dword ptr [rbx+r15*4]
 cmp rsi,rawImg
 jb renorm
 lea rbx,[r9+rbp*8]
 inc dword ptr [rbx+r15*4]
 inc dword ptr [r11+r15*4]
renorm:
 mov eax,r12d
 xor eax,r13d
 cmp eax,01000000h
 jae normDone
 cmp rdi,cursorEnd
 jae failCodec
ifdef ENCODE
 mov eax,r12d
 shr eax,24
 mov [rdi],al
else
 shl r14d,8
 mov r14b,[rdi]
endif
 inc rdi
 shl r12d,8
 shl r13d,8
 or r13d,255
 jmp renorm
normDone:
 lea ebp,[r15+rbp*2]
 shr limit2,1
 cmp ebp,limit1
 jb bitStep
 sub ebp,limit1
ifndef ENCODE
 mov [rsi],bpl
endif
 cmp rsi,rawImg
 jae imageNext
 inc rsi
imageNext:
 inc rsi
 cmp rsi,rawEnd
 jb symbol
ifdef ENCODE
 bswap r12d
 mov [rdi],r12d
 add rdi,4
endif
 mov rax,rdi
 sub rax,baseOut
 jmp codecReturn
failCodec:
 xor eax,eax
codecReturn:
 pop r15
 pop r14
 pop r13
 pop r12
 pop rdi
 pop rsi
 pop rbp
 pop rbx
 ret
Codec endp

if RESO eq 27 or RESO eq 54
 sizeBase equ 162
 sizeStep equ 54
else
 sizeBase equ 144
 sizeStep equ 72
endif
extrn CreateCompatibleDC:proc,CreateDIBSection:proc,SelectObject:proc,DeleteDC:proc,DeleteObject:proc
extrn UpdateLayeredWindow:proc
FRAME_BYTES equ 432*432*4
FRAMES equ 4362
POSES equ 78
.data
bmi dd 40,432,-432
 dw 1,32
 dd 0,0,0,0,0,0
blend db 0,0,255,1
lastPose dd -1
side dd sizeBase+sizeStep
.data?
memdc dq ?
bitmap dq ?
oldbmp dq ?
dibBits dq ?
db 512 dup(?)
clip db PACKLEN dup(?)
movie dq ?

origin dq ?
winSize dd 2 dup(?)
coord dw 432 dup(?)
.code
LoadMovie proc
 sub rsp,56
 lea rdx,packedClip
 lea r8,packedEnd
 lea rcx,clip
 mov movie,rcx
 call Codec
 lea rdx,packedClip
 add rax,rdx
 lea rcx,packedEnd
 cmp rax,rcx
 jne mvbad
 mov eax,1
 add rsp,56
 ret
mvbad:
 xor eax,eax
 add rsp,56
 ret
LoadMovie endp
FreeVideo proc
 sub rsp,40
 cmp memdc,0
 je noDC
 mov rcx,memdc
 mov rdx,oldbmp
 call SelectObject
 mov rcx,bitmap
 call DeleteObject
 mov rcx,memdc
 call DeleteDC
 mov memdc,0
noDC:
 add rsp,40
 ret
FreeVideo endp
MakeVideo proc
 sub rsp,56
 call FreeVideo
 mov eax,side
 mov winSize,eax
 mov winSize+4,eax
 mov bmi+4,eax
 neg eax
 mov bmi+8,eax
 mov r8d,side
 lea r9,coord
 xor ecx,ecx
luts:
 imul eax,ecx,RESO*2
 add eax,RESO
 xor edx,edx
 div r8d
 shr eax,1
 mov [r9+rcx*2],ax
 inc ecx
 cmp ecx,r8d
 jb luts
 mov lastPose,-1
 xor ecx,ecx
 call CreateCompatibleDC
 test rax,rax
 jz mkbad
 mov memdc,rax
 mov rcx,rax
 lea rdx,bmi
 xor r8d,r8d
 lea r9,dibBits
 mov qword ptr [rsp+32],0
 mov qword ptr [rsp+40],0
 call CreateDIBSection
 test rax,rax
 jz mkbad
 mov bitmap,rax
 mov rdx,rax
 mov rcx,memdc
 call SelectObject
 mov oldbmp,rax
 mov eax,1
 add rsp,56
 ret
mkbad:
 xor eax,eax
 add rsp,56
 ret
MakeVideo endp
; ecx = decoded pose number
DrawPose proc
 push rbx
 push rsi
 push rdi
 sub rsp,80
 cmp ecx,POSES
 jae drawbad
 cmp ecx,lastPose
 je already
 mov ebx,ecx
 imul eax,ebx,RESO*RESO
 lea rsi,clip+FRAMES*2
 add rsi,rax
 mov rdi,dibBits
 lea r10,palette
 lea r9,coord
 mov r11d,side
 xor r8d,r8d
drawY:
 movzx eax,word ptr [r9+r8*2]
 imul eax,eax,RESO
 lea rdx,[rsi+rax]
 xor ecx,ecx
drawX:
 movzx eax,word ptr [r9+rcx*2]
 movzx eax,byte ptr [rdx+rax]
 mov eax,[r10+rax*4]
 stosd
 inc ecx
 cmp ecx,r11d
 jb drawX
 inc r8d
 cmp r8d,r11d
 jb drawY
 mov rcx,hwnd
 xor edx,edx
 xor r8d,r8d
 lea r9,winSize
 mov rax,memdc
 mov [rsp+32],rax
 lea rax,origin
 mov [rsp+40],rax
 mov qword ptr [rsp+48],0
 lea rax,blend
 mov [rsp+56],rax
 mov qword ptr [rsp+64],2
 call UpdateLayeredWindow
 test eax,eax
 jz drawbad
 mov lastPose,ebx
already:
 mov eax,1
 jmp drawDone
drawbad:
 xor eax,eax
drawDone:
 add rsp,80
 pop rdi
 pop rsi
 pop rbx
 ret
DrawPose endp
DrawFrame proc
 mov eax,playHead
 xor edx,edx
 mov ecx,1600
 div ecx
 mov rdx,movie
 movzx ecx,word ptr [rdx+rax*2]
 jmp DrawPose
DrawFrame endp

extrn waveOutOpen:proc,waveOutPrepareHeader:proc,waveOutWrite:proc,waveOutGetPosition:proc
extrn waveOutReset:proc,waveOutPause:proc,waveOutRestart:proc,waveOutClose:proc,waveOutUnprepareHeader:proc
extrn GetTickCount64:proc
; At 48kHz 40 ms is 1920 sample frames. Five buffers, private gain.
BLOCK equ 1920
BUFFERS equ 5
.data
waveFmt dw 1,2
 dd RATE,RATE*4
 dw 4,16,0
vol dd 20
.data?
audioDev dq ?
waveHeaders db 48*BUFFERS dup(?)
pcmQueue dd BLOCK*BUFFERS dup(?)
mmTime dd 4 dup(?)
lastTime dq ?
lastSample dd ?
nextSample dd ?
paused dd ?
muted dd ?
solo dd ?
inReset dd ?
loopsDone dd ?
lastErrorMM dd ?
.code
; rcx points to a WAVEHDR. Apply the local gain while filling the queue.
Queue proc
 push rbx
 push rdi
 push rsi
 sub rsp,64
 mov rbx,rcx
 mov rdi,[rbx]
 mov r10d,nextSample
 mov eax,vol
 cmp muted,0
 je audible
 xor eax,eax
audible:
 imul eax,eax,65536
 xor edx,edx
 mov ecx,100
 div ecx
 mov r9d,eax
 mov ecx,BLOCK
fillPCM:
 cmp r10d,chunkStart
 jb renderNext
 cmp r10d,chunkEnd
 jb samplesReady
renderNext:
 mov [rsp+32],r10d
 mov [rsp+36],ecx
 mov [rsp+40],r9d
 mov ecx,r10d
 call Render
 mov r10d,[rsp+32]
 mov ecx,[rsp+36]
 mov r9d,[rsp+40]
samplesReady:
 lea rsi,stereo
 lea r11,speaker
 mov r8d,r10d
 sub r8d,chunkStart
 cmp solo,0
 jne mono
 movsx eax,word ptr [rsi+r8*4]
 movsx edx,word ptr [rsi+r8*4+2]
 jmp gain
mono:
 movsx eax,word ptr [r11+r8*2]
 mov edx,eax
gain:
 imul eax,r9d
 imul edx,r9d
 sar eax,16
 sar edx,16
 mov [rdi],ax
 mov [rdi+2],dx
 add rdi,4
 inc r10d
 cmp r10d,NSAMPLES
 jb nextPCM
 xor r10d,r10d
nextPCM:
 dec ecx
 jnz fillPCM
 mov nextSample,r10d
 mov rcx,audioDev
 mov rdx,rbx
 mov r8d,48
 call waveOutWrite
 add rsp,64
 pop rsi
 pop rdi
 pop rbx
 ret
Queue endp
; Audio device time drives the picture, including wrap and pause.
ReadClock proc
 sub rsp,40
 cmp paused,0
 jne clockDone
 cmp audioDev,0
 je wall
 mov mmTime,2
 mov rcx,audioDev
 lea rdx,mmTime
 mov r8d,12
 call waveOutGetPosition
 test eax,eax
 jnz clockDone
 mov eax,mmTime+4
 cmp mmTime,2
 je ticks
 cmp mmTime,4
 jne asMs
 shr eax,2
 jmp ticks
asMs:
 imul eax,eax,48
ticks:
 mov edx,eax
 sub eax,lastSample
 mov lastSample,edx
 cmp eax,NSAMPLES
 jb stepClock
 xor eax,eax
 jmp stepClock
wall:
 call GetTickCount64
 mov rdx,rax
 sub rax,lastTime
 mov lastTime,rdx
 imul eax,eax,48
stepClock:
 add eax,playHead
 cmp eax,NSAMPLES
 jb storeClock
 xor edx,edx
 mov ecx,NSAMPLES
 div ecx
 add loopsDone,eax
 mov eax,edx
storeClock:
 mov playHead,eax
clockDone:
 add rsp,40
 ret
ReadClock endp
CloseAudio proc
 push rbx
 sub rsp,32
 cmp audioDev,0
 je soundClosed
 mov inReset,1
 mov rcx,audioDev
 call waveOutReset
 xor ebx,ebx
unprep:
 lea rdx,waveHeaders
 add rdx,rbx
 test dword ptr [rdx+24],2
 jz unNext
 mov rcx,audioDev
 mov r8d,48
 call waveOutUnprepareHeader
unNext:
 add ebx,48
 cmp ebx,48*BUFFERS
 jb unprep
 mov rcx,audioDev
 call waveOutClose
 mov audioDev,0
soundClosed:
 call GetTickCount64
 mov lastTime,rax
 add rsp,32
 pop rbx
 ret
CloseAudio endp
; Priming is done paused, so sample zero cannot be lost during setup.
OpenAudio proc
 push rbx
 push rsi
 push rdi
 sub rsp,48
 mov eax,playHead
 mov nextSample,eax
 mov lastSample,0
 mov inReset,1
 lea rcx,audioDev
 mov edx,-1
 lea r8,waveFmt
 mov r9,hwnd
 mov qword ptr [rsp+32],0
 mov qword ptr [rsp+40],10000h
 call waveOutOpen
 test eax,eax
 jnz failedAudio
 mov rcx,audioDev
 call waveOutPause
 lea rdi,waveHeaders
 mov ecx,48*BUFFERS
 xor eax,eax
 rep stosb
 lea rbx,waveHeaders
 lea rsi,pcmQueue
 mov edi,BUFFERS
prime:
 mov [rbx],rsi
 mov dword ptr [rbx+8],BLOCK*4
 mov rcx,audioDev
 mov rdx,rbx
 mov r8d,48
 call waveOutPrepareHeader
 test eax,eax
 jnz failedAudio
 mov rcx,rbx
 call Queue
 test eax,eax
 jnz failedAudio
 add rbx,48
 add rsi,BLOCK*4
 dec edi
 jnz prime
 mov inReset,0
 cmp paused,0
 jne readyAudio
 mov rcx,audioDev
 call waveOutRestart
 test eax,eax
 jnz failedAudio
readyAudio:
 mov eax,1
 jmp audioOut
failedAudio:
 mov lastErrorMM,eax
 call CloseAudio
 xor eax,eax
audioOut:
 add rsp,48
 pop rdi
 pop rsi
 pop rbx
 ret
OpenAudio endp
; A generation check via WHDR_DONE prevents double queueing stale
; messages after a seek (the same header addresses are reused).
Refill proc
 cmp inReset,0
 jne noupdate
 cmp audioDev,0
 je noupdate
 lea rax,waveHeaders
 sub rcx,rax
 cmp rcx,48*(BUFFERS-1)
 ja noupdate
 mov r8,rax
 mov rax,rcx
 xor edx,edx
 mov ecx,48
 div ecx
 test edx,edx
 jnz noupdate
 imul eax,eax,48
 lea rcx,[r8+rax]
 test dword ptr [rcx+24],1
 jz noupdate
 sub rsp,40
 call Queue
 test eax,eax
 jz queueOK
 mov lastErrorMM,eax
 call CloseAudio
queueOK:
 add rsp,40
noupdate:
 ret
Refill endp
SeekTo proc
 push rbx
 sub rsp,32
 mov ebx,ecx
 call CloseAudio
 mov playHead,ebx
 call DrawFrame
 call OpenAudio
 add rsp,32
 pop rbx
 ret
SeekTo endp
TogglePause proc
 sub rsp,40
 call ReadClock
 xor paused,1
 mov rcx,audioDev
 test rcx,rcx
 jz silentPause
 cmp paused,0
 je unpause
 call waveOutPause
 jmp pauseEnd
unpause:
 call waveOutRestart
 jmp pauseEnd
silentPause:
 call GetTickCount64
 mov lastTime,rax
pauseEnd:
 add rsp,40
 ret
TogglePause endp

extrn AppendMenuW:proc,CreatePopupMenu:proc,TrackPopupMenu:proc,DestroyMenu:proc
extrn MultiByteToWideChar:proc,wsprintfA:proc,SetForegroundWindow:proc,GetCursorPos:proc,PostMessageA:proc
extrn GetWindowLongPtrA:proc,SetWindowLongPtrA:proc,SetWindowPos:proc,IsWindowVisible:proc
extrn Shell_NotifyIconA:proc
.data
trayTip db 'ORBIT  /  GP-chan    |    Left: show / unlock     Right: controls',0
titleFmt db 'ORBIT    %02u:%02u  /  02:25     %s   %u%%',0
chipLabel db 'CHIP',0
pcLabel db 'PULSE',0
sPause db '일시 정지',9,'더블클릭',0
sPlay db '이어 재생',9,'더블클릭',0
sMute db '음소거',9,'가운데 클릭',0
sChip db '스테레오 칩튠',0
sBeep db 'PC 스피커풍 단음',0
sVol db '음량',9,'휠',0
sVoice db '음색',0
sTime db '구간 이동',0
sFromStart db '00:00    처음부터',0
sHook db '00:15    첫 번째 후렴',0
sBridge db '00:46    간주',0
sSit db '00:57    앉아서 춤추기',0
sDuo db '01:16    두 번째 듀엣',0
sLast db '02:19    마지막 소절',0
sSize db '크기',9,'Ctrl + 휠',0
sTop db '항상 위에 표시',0
sPass db '클릭 통과',9,'트레이 클릭으로 해제',0
sShow db '캐릭터 표시',0
sReset db '기본 위치로',0
sClose db '종료',0
sNoSound db '오디오 장치 다시 연결',0
if sizeBase eq 162
s144 db '162 px',0
s216 db '216 px',0
s288 db '270 px',0
s360 db '324 px',0
s432 db '378 px',0
else
s144 db '144 px',0
s216 db '216 px',0
s288 db '288 px',0
s360 db '360 px',0
s432 db '432 px',0
endif
volfmt db '%u%%',0
seekList dd 0,PICKUP+BARLEN*8-SLICE*6,PICKUP+BARLEN*24,1719*1600,PICKUP+BARLEN*40,PICKUP+BARLEN*74-SLICE*6
alwaysTop dd 1
sizeID dd 1
.data?
tray db 528 dup(?)
wideText dw 400 dup(?)
labelText db 300 dup(?)
cursorPt dd 2 dup(?)
clickThru dd ?
menuOpen dd ?
.code
Utf8 proc
 sub rsp,56
 mov r8,rcx
 mov ecx,65001
 xor edx,edx
 mov r9d,-1
 lea rax,wideText
 mov [rsp+32],rax
 mov qword ptr [rsp+40],400
 call MultiByteToWideChar
 lea rax,wideText
 add rsp,56
 ret
Utf8 endp
; Menu label in rcx, command ID or submenu in rdx, flags in r8d.
Item proc
 sub rsp,56
 mov [rsp+32],rdx
 mov [rsp+40],r8d
 call Utf8
 mov r9,rax
 mov rcx,rbx
 mov edx,[rsp+40]
 mov r8,[rsp+32]
 call AppendMenuW
 add rsp,56
 ret
Item endp
menuLine macro title_,num_,flags_
 lea rcx,title_
 mov rdx,num_
 mov r8d,flags_
 call Item
endm
checked macro title_,num_,value_,match_
 cmp value_,match_
 sete al
 movzx eax,al
 shl eax,3
 menuLine title_,num_,eax
endm
separator macro
 mov rcx,rbx
 mov edx,800h
 xor r8d,r8d
 xor r9d,r9d
 call AppendMenuW
endm
submenu macro title_
 mov rdx,rbx
 mov rbx,rsi
 lea rcx,title_
 mov r8d,10h
 call Item
endm
Popup proc
 push rbx
 push rsi
 push rdi
 sub rsp,64
 cmp menuOpen,0
 jne closePop
 mov menuOpen,1
 cmp testing,0
 jne silentMenu
 lea rcx,cursorPt
 call GetCursorPos
 mov rcx,hwnd
 call SetForegroundWindow
silentMenu:
 call CreatePopupMenu
 mov rbx,rax
 mov rsi,rax
 mov eax,playHead
 xor edx,edx
 mov ecx,RATE
 div ecx
 xor edx,edx
 mov ecx,60
 div ecx
 mov r8d,eax
 mov r9d,edx
 lea rax,chipLabel
 lea rcx,pcLabel
 cmp solo,0
 cmovne rax,rcx
 mov [rsp+32],rax
 mov eax,vol
 cmp muted,0
 je setvolLabel
 xor eax,eax
setvolLabel:
 mov [rsp+40],eax
 lea rcx,labelText
 lea rdx,titleFmt
 call wsprintfA
 menuLine labelText,0,3
 separator
 cmp paused,0
 je isPlaying
 menuLine sPlay,1,0
 jmp afterPP
isPlaying:
 menuLine sPause,1,0
afterPP:
 call CreatePopupMenu
 mov rbx,rax
 menuLine sFromStart,50,0
 menuLine sHook,51,0
 menuLine sBridge,52,0
 menuLine sSit,53,0
 menuLine sDuo,54,0
 menuLine sLast,55,0
 submenu sTime
 separator
 checked sMute,2,muted,1
 call CreatePopupMenu
 mov rbx,rax
 xor edi,edi
volLoop:
 lea rcx,labelText
 lea rdx,volfmt
 imul r8d,edi,10
 call wsprintfA
 imul eax,edi,10
 cmp eax,vol
 sete al
 movzx r8d,al
 shl r8d,3
 lea edx,[rdi+30]
 lea rcx,labelText
 call Item
 inc edi
 cmp edi,11
 jb volLoop
 submenu sVol
 call CreatePopupMenu
 mov rbx,rax
 checked sChip,3,solo,0
 checked sBeep,4,solo,1
 submenu sVoice
 cmp audioDev,0
 jne hasAudio
 menuLine sNoSound,10,0
hasAudio:
 separator
 call CreatePopupMenu
 mov rbx,rax
 checked s144,20,sizeID,0
 checked s216,21,sizeID,1
 checked s288,22,sizeID,2
 checked s360,23,sizeID,3
 checked s432,24,sizeID,4
 submenu sSize
 checked sTop,8,alwaysTop,1
 checked sPass,6,clickThru,1
 mov rcx,hwnd
 call IsWindowVisible
 test eax,eax
 setnz al
 movzx eax,al
 shl eax,3
 menuLine sShow,7,eax
 menuLine sReset,9,0
 separator
 menuLine sClose,5,0
 cmp testing,0
 je showPopup
 mov rcx,rsi
 call GetMenuItemCount
 cmp eax,15
 jb failNow
 mov rcx,rsi
 call DestroyMenu
 mov menuOpen,0
 jmp closePop
showPopup:
 mov rcx,rsi
 mov edx,182h
 mov r8d,cursorPt
 mov r9d,cursorPt+4
 mov qword ptr [rsp+32],0
 mov rax,hwnd
 mov [rsp+40],rax
 mov qword ptr [rsp+48],0
 call TrackPopupMenu
 mov edi,eax
 mov rcx,rsi
 call DestroyMenu
 mov menuOpen,0
 mov rcx,hwnd
 xor edx,edx
 xor r8d,r8d
 xor r9d,r9d
 call PostMessageA
 test edi,edi
 jz closePop
 mov ecx,edi
 call Command
closePop:
 add rsp,64
 pop rdi
 pop rsi
 pop rbx
 ret
Popup endp
AddTray proc
 push rsi
 push rdi
 sub rsp,40
 lea rdi,tray
 mov dword ptr [rdi],528
 mov rax,hwnd
 mov [rdi+8],rax
 mov dword ptr [rdi+16],1
 mov dword ptr [rdi+20],7
 mov dword ptr [rdi+24],8001h
 mov rax,appIcon
 mov [rdi+32],rax
 lea rsi,trayTip
 add rdi,40
copyTip:
 lodsb
 stosb
 test al,al
 jnz copyTip
 xor ecx,ecx
 lea rdx,tray
 call Shell_NotifyIconA
 mov trayAdded,eax
 add rsp,40
 pop rdi
 pop rsi
 ret
AddTray endp


; Reposition without stealing focus.
MoveXY proc
 sub rsp,56
 mov r8d,ecx
 mov r9d,edx
 mov rcx,hwnd
 xor edx,edx
 mov qword ptr [rsp+32],0
 mov qword ptr [rsp+40],0
 mov qword ptr [rsp+48],15h
 call SetWindowPos
 add rsp,56
 ret
MoveXY endp
PlaceHome proc
 push rsi
 push rdi
 sub rsp,40
 mov ecx,30h
 xor edx,edx
 lea r8,workArea
 xor r9d,r9d
 call SystemParametersInfoA
 mov esi,workArea+8
 sub esi,side
 sub esi,34
 mov edi,workArea+12
 sub edi,side
 sub edi,10
 xor ecx,ecx
 lea rdx,buddy
 call FindWindowW
 test rax,rax
 jz homeOK
 mov rcx,rax
 lea rdx,friendRect
 call GetWindowRect
 cmp esi,friendRect+8
 jge homeOK
 cmp edi,friendRect+12
 jge homeOK
 mov eax,friendRect
 sub eax,side
 sub eax,16
 cmp eax,workArea
 jl homeOK
 cmp eax,esi
 cmovl esi,eax
homeOK:
 mov ecx,esi
 mov edx,edi
 call MoveXY
 add rsp,40
 pop rdi
 pop rsi
 ret
PlaceHome endp
ChangeSize proc
 push rbx
 sub rsp,32
 cmp ecx,4
 ja sizeDone
 cmp ecx,sizeID
 je sizeDone
 mov sizeID,ecx
 imul ebx,ecx,sizeStep
 add ebx,sizeBase
 mov rcx,hwnd
 lea rdx,windowRect
 call GetWindowRect
 mov side,ebx
 call MakeVideo
 test eax,eax
 jz failNow
 call DrawFrame
 test eax,eax
 jz failNow
 mov ecx,windowRect
 add ecx,windowRect+8
 sub ecx,ebx
 sar ecx,1
 mov edx,windowRect+12
 sub edx,ebx
 call MoveXY
sizeDone:
 add rsp,32
 pop rbx
 ret
ChangeSize endp
SetPass proc
 sub rsp,40
 mov rcx,hwnd
 mov edx,-20
 call GetWindowLongPtrA
 and eax,0ffffffdfh
 cmp clickThru,0
 je setWS
 or eax,20h
setWS:
 mov r8,rax
 mov rcx,hwnd
 mov edx,-20
 call SetWindowLongPtrA
 add rsp,40
 ret
SetPass endp
ShowMe proc
 mov rcx,hwnd
 mov edx,4
 jmp ShowWindow
ShowMe endp
; IDs 1..10 actions, 20..24 size, 30..40 gain, 50..55 section.
Command proc
 sub rsp,56
 cmp ecx,1
 jne notPause
 call TogglePause
 jmp cmdDone
notPause:
 cmp ecx,2
 jne notMute
 xor muted,1
 cmp vol,0
 jne cmdDone
 mov vol,20
 mov muted,0
 jmp cmdDone
notMute:
 cmp ecx,3
 jb cmdDone
 cmp ecx,4
 ja notMode
 sub ecx,3
 mov solo,ecx
 jmp cmdDone
notMode:
 cmp ecx,5
 jne notQuit
 mov rcx,hwnd
 call DestroyWindow
 jmp cmdDone
notQuit:
 cmp ecx,6
 jne notPass
 cmp trayAdded,0
 je cmdDone
 xor clickThru,1
 call SetPass
 jmp cmdDone
notPass:
 cmp ecx,7
 jne notVis
 cmp trayAdded,0
 je cmdDone
 mov rcx,hwnd
 call IsWindowVisible
 test eax,eax
 jz unhide
 mov rcx,hwnd
 xor edx,edx
 call ShowWindow
 jmp cmdDone
unhide:
 call ShowMe
 jmp cmdDone
notVis:
 cmp ecx,8
 jne notTop
 xor alwaysTop,1
 mov rcx,hwnd
 mov rdx,-2
 cmp alwaysTop,0
 je updateZ
 inc rdx
updateZ:
 xor r8d,r8d
 xor r9d,r9d
 mov qword ptr [rsp+32],0
 mov qword ptr [rsp+40],0
 mov qword ptr [rsp+48],13h
 call SetWindowPos
 jmp cmdDone
notTop:
 cmp ecx,9
 jne notHome
 mov clickThru,0
 call SetPass
 call PlaceHome
 call ShowMe
 jmp cmdDone
notHome:
 cmp ecx,10
 jne notReopen
 mov ecx,playHead
 call SeekTo
 jmp cmdDone
notReopen:
 cmp ecx,20
 jb cmdDone
 cmp ecx,24
 ja notSize
 sub ecx,20
 call ChangeSize
 jmp cmdDone
notSize:
 cmp ecx,30
 jb cmdDone
 cmp ecx,40
 ja notVolume
 sub ecx,30
 imul ecx,ecx,10
 mov vol,ecx
 mov muted,0
 jmp cmdDone
notVolume:
 cmp ecx,50
 jb cmdDone
 cmp ecx,55
 ja cmdDone
 lea rax,seekList
 mov ecx,[rax+rcx*4-200]
 call SeekTo
cmdDone:
 add rsp,56
 ret
Command endp

WndProc proc
 sub rsp,72
 cmp edx,113h
 je timerMsg
 cmp edx,3bdh
 je bufferMsg
 cmp edx,201h
 je downMsg
 cmp edx,202h
 je upMsg
 cmp edx,200h
 je moveMsg
 cmp edx,203h
 je doubleMsg
 cmp edx,205h
 je rightMsg
 cmp edx,208h
 je midMsg
 cmp edx,20ah
 je wheelMsg
 cmp edx,215h
 je captureGone
 cmp edx,21h
 je nofocus
 cmp edx,8001h
 je trayMsg
 cmp edx,8002h
 je restoreMsg
 cmp edx,2
 je destroyMsg
 cmp edx,restartID
 je recreateTray
 call DefWindowProcA
 jmp procEnd
timerMsg:
 call ReadClock
 call DrawFrame
 test eax,eax
 jz failNow
 cmp testing,0
 je handled
 call CheckLoop
 jmp handled
bufferMsg:
 mov rcx,r9
 call Refill
 jmp handled
nofocus:
 mov eax,3
 jmp procEnd
downMsg:
 mov dragging,1
 call SetCapture
 mov rcx,hwnd
 lea rdx,windowRect
 call GetWindowRect
 lea rcx,dragXY
 call GetCursorPos
 mov eax,windowRect
 sub dragXY,eax
 mov eax,windowRect+4
 sub dragXY+4,eax
 jmp handled
upMsg:
 mov dragging,0
 call ReleaseCapture
 jmp handled
captureGone:
 mov dragging,0
 jmp handled
moveMsg:
 cmp dragging,0
 je handled
 lea rcx,cursorPt
 call GetCursorPos
 mov ecx,cursorPt
 sub ecx,dragXY
 mov edx,cursorPt+4
 sub edx,dragXY+4
 call MoveXY
 jmp handled
doubleMsg:
 call TogglePause
 jmp handled
rightMsg:
 call Popup
 jmp handled
midMsg:
 mov ecx,2
 call Command
 jmp handled
wheelMsg:
 mov eax,1
 test r8d,80000000h
 jz wheelDir
 neg eax
wheelDir:
 test r8d,8
 jz wheelGain
 mov ecx,sizeID
 add ecx,eax
 call ChangeSize
 jmp handled
wheelGain:
 imul eax,eax,5
 add eax,vol
 xor edx,edx
 test eax,eax
 cmovs eax,edx
 mov edx,100
 cmp eax,edx
 cmovg eax,edx
 mov vol,eax
 mov muted,0
 jmp handled
trayMsg:
 cmp r9d,205h
 je rightMsg
 cmp r9d,202h
 jne handled
 cmp clickThru,0
 jne restoreMsg
 mov ecx,7
 call Command
 jmp handled
restoreMsg:
 mov ecx,9
 call Command
 jmp handled
recreateTray:
 cmp ready,0
 je handled
 call AddTray
 cmp trayAdded,0
 jne handled
 jmp restoreMsg
destroyMsg:
 mov ready,0
 mov edx,1
 call KillTimer
 cmp trayAdded,0
 je removeDone
 mov ecx,2
 lea rdx,tray
 call Shell_NotifyIconA
removeDone:
 call CloseAudio
 call FreeVideo

 xor ecx,ecx
 call PostQuitMessage
handled:
 xor eax,eax
procEnd:
 add rsp,72
 ret
WndProc endp
; /check runs on a hidden layered window with a silent device queue.
; Validates every time code and every pose at each supported resolution.
.data?
checkStage dd ?
cutTime dq ?
freezeAt dd ?
cycleStart dq ?
.code
CheckAll proc
 push rbx
 push rsi
 push rdi
 sub rsp,32
 call Popup
 cmp appIcon,0
 je failNow
 mov rsi,movie
 xor edi,edi
checkTbl:
 cmp word ptr [rsi+rdi*2],POSES
 jae failNow
 inc edi
 cmp edi,FRAMES
 jb checkTbl
 xor ebx,ebx
checkSize:
 mov ecx,ebx
 call ChangeSize
 xor edi,edi
checkPose:
 mov ecx,edi
 call DrawPose
 test eax,eax
 jz failNow
 mov rsi,dibBits
 mov ecx,side
 imul ecx,ecx
 cmp dword ptr [rsi],0
 jne failNow
 xor edx,edx
checkArea:
 cmp byte ptr [rsi+rcx*4-1],128
 adc edx,0
 dec ecx
 jnz checkArea
 mov eax,side
 imul eax,eax
 mov ecx,eax
 shr eax,2
 cmp edx,eax
 jb failNow
 imul ecx,ecx,9
 imul edx,edx,10
 cmp edx,ecx
 ja failNow
 inc edi
 cmp edi,POSES
 jb checkPose
 inc ebx
 cmp ebx,5
 jb checkSize
 mov ecx,1
 call ChangeSize
 lea rcx,sPause
 call Utf8
 cmp word ptr [rax],0c77ch
 jne failNow
 call GetTickCount64
 mov cycleStart,rax
 add rax,850
 mov cutTime,rax
 add rsp,32
 pop rdi
 pop rsi
 pop rbx
 ret
CheckAll endp
CheckLoop proc
 sub rsp,40
 call GetTickCount64
 cmp rax,cutTime
 jb checkreturn
 cmp audioDev,0
 je noDevice
 cmp testing,2
 jne checkShort
 sub rax,cycleStart
 cmp rax,147000
 ja noClock
 cmp loopsDone,1
 jb checkreturn
 cmp rax,144500
 jb noClock
 cmp playHead,48000
 ja noClock
 jmp passTest
checkShort:
 cmp checkStage,0
 jne checkFreeze
 cmp playHead,30000
 jb noClock
 mov ecx,1
 call Command
 mov eax,playHead
 mov freezeAt,eax
 mov checkStage,1
 call GetTickCount64
 add rax,260
 mov cutTime,rax
 jmp checkreturn
checkFreeze:
 cmp checkStage,1
 jne checkWrap
 mov eax,playHead
 cmp eax,freezeAt
 jne noClock
 mov ecx,4
 call Command
 mov ecx,NSAMPLES-24000
 call SeekTo
 mov ecx,1
 call Command
 mov checkStage,2
 call GetTickCount64
 add rax,900
 mov cutTime,rax
 jmp checkreturn
checkWrap:
 cmp loopsDone,1
 jne noClock
 cmp playHead,9000
 jb noClock
 cmp playHead,36000
 ja noClock
passTest:
 mov passed,1
 mov rcx,hwnd
 call DestroyWindow
checkreturn:
 add rsp,40
 ret
noDevice:
 mov ecx,41
 call ExitProcess
noClock:
 mov ecx,42
 call ExitProcess
CheckLoop endp


start:
 sub rsp,136
 call SetProcessDPIAware
 call GetCommandLineA
 mov rbx,rax
 mov rcx,rax
 call lstrlenA
 cmp eax,6
 jb normal
 lea rcx,[rbx+rax-6]
 lea rdx,checkFlag
 mov rsi,rcx
 call lstrcmpiA
 test eax,eax
 jz goCheck
 mov rcx,rsi
 lea rdx,cycleFlag
 call lstrcmpiA
 test eax,eax
 jnz normal
 mov testing,2
 jmp silentTest
goCheck:
 mov testing,1
silentTest:
 mov muted,1
 jmp initialize
normal:
 lea rcx,winClass
 xor edx,edx
 call FindWindowA
 test rax,rax
 jz initialize
 mov rcx,rax
 mov edx,8002h
 xor r8d,r8d
 xor r9d,r9d
 call PostMessageA
 xor ecx,ecx
 call ExitProcess
initialize:
 xor ecx,ecx
 call GetModuleHandleA
 mov hInst,rax
 lea rcx,shellRestart
 call RegisterWindowMessageA
 mov restartID,eax
 call LoadMovie
 test eax,eax
 jz failNow
 call Synth
 test eax,eax
 jz failNow
 lea rbx,wc
 mov dword ptr [rbx],80
 mov dword ptr [rbx+4],8
 lea rax,WndProc
 mov [rbx+8],rax
 mov rax,hInst
 mov [rbx+24],rax
 lea rax,winClass
 mov [rbx+64],rax
 mov rcx,hInst
 mov edx,1
 call LoadIconA
 mov appIcon,rax
 mov [rbx+32],rax
 mov [rbx+72],rax
 xor ecx,ecx
 mov edx,32649
 call LoadCursorA
 mov [rbx+40],rax
 mov rcx,rbx
 call RegisterClassExA
 test eax,eax
 jz failNow
 mov ecx,80088h
 lea rdx,winClass
 lea r8,caption
 mov r9d,80000000h
 mov qword ptr [rsp+32],0
 mov qword ptr [rsp+40],0
 mov qword ptr [rsp+48],216
 mov qword ptr [rsp+56],216
 mov qword ptr [rsp+64],0
 mov qword ptr [rsp+72],0
 mov rax,hInst
 mov [rsp+80],rax
 mov qword ptr [rsp+88],0
 call CreateWindowExA
 test rax,rax
 jz failNow
 mov hwnd,rax
 call PlaceHome
 call MakeVideo
 test eax,eax
 jz failNow
 call DrawFrame
 test eax,eax
 jz failNow
 cmp testing,0
 jne runCheck
 call AddTray
 call ShowMe
 mov ready,1
 jmp startClock
runCheck:
 call CheckAll
startClock:
 call OpenAudio
 mov rcx,hwnd
 mov edx,1
 mov r8d,15
 xor r9d,r9d
 call SetTimer
 test rax,rax
 jz failNow
pump:
 lea rcx,msg
 xor edx,edx
 xor r8d,r8d
 xor r9d,r9d
 call GetMessageA
 test eax,eax
 jle quit
 lea rcx,msg
 call TranslateMessage
 lea rcx,msg
 call DispatchMessageA
 jmp pump
quit:
 xor ecx,ecx
 cmp testing,0
 je exitApp
 cmp passed,1
 je exitApp
 mov ecx,50
exitApp:
 call ExitProcess
failNow:
 and rsp,-16
 sub rsp,32
 cmp testing,0
 jne quitError
 xor ecx,ecx
 lea rdx,errorText
 lea r8,caption
 mov r9d,10h
 call MessageBoxA
quitError:
 mov ecx,11
 call ExitProcess

; No resource compiler. The icon directory below is assembled straight
; into the Windows executable. The movie stream lives in .const.
option dotname
.rsrc segment readonly align(4) 'DATA'
rootDir label byte
 dd 0,0,0,20000h
 dd 3,80000000h+(iconType-rootDir)
 dd 14,80000000h+(groupType-rootDir)
iconType label byte
 dd 0,0,0,10000h
 dd 1,80000000h+(iconName-rootDir)
groupType label byte
 dd 0,0,0,10000h
 dd 1,80000000h+(groupName-rootDir)
iconName label byte
 dd 0,0,0,10000h
 dd 0,iconEntry-rootDir
groupName label byte
 dd 0,0,0,10000h
 dd 0,groupEntry-rootDir
iconEntry label byte
 dd imagerel iconDIB,1128,0,0
groupEntry label byte
 dd imagerel iconGroup,20,0,0
iconGroup label byte
 dw 0,1,1
 db 16,16,0,0
 dw 1,32
 dd 1128
 dw 1
iconDIB label byte
 dq 00000001000000028h,00020000100000020h,00000040000000000h,00000000000000000h,00000000000000000h,00000000000000000h,00c01010100000000h,034070507610d0b0dh
 dq 03106040600000000h,00f0201025c0e0b0eh,00000000000000000h,00000000000000000h,00000000000000000h,00000000000000000h,04a0a080a00000000h,0d9525159ff8c929ch
 dq 0dd57525700000000h,08b151b23ff727d8bh,000000000410a1015h,00000000000000000h,00000000000000000h,00000000000000000h,00801000100000000h,0ff636a79fa4f5361h
 dq 0fe4f484ea3201b1eh,0ff464d53ff39373eh,00000000077152027h,00000000000000000h,00000000000000000h,00000000000000000h,00300000000000000h,0ffede5e9f1857f84h
 dq 0ff545259ff837c80h,0ff989398ff4a4349h,059161315b23f3d40h,00000000019030203h,00000000000000000h,00000000000000000h,02c05040500000000h,0ffccc6caffaca5a9h
 dq 0ff5d575bff968f93h,0ff6e686cff524c51h,0ff746e73ffd1cbcfh,000000000c1827a7dh,00000000000000000h,00000000000000000h,0e870696d3e191718h,0fff7f0f4ff696367h
 dq 0ff5a5459ffcdc7cbh,0ff7a7377ff62646eh,0e2544f53ff756f73h,0000000005a2d292bh,00000000000000000h,00000000000000000h,0ffefe0e08b413d40h,0ffb0a9adff3e393eh
 dq 0ff877d81ff878085h,0ffa59da1ffa2a5afh,0f9958d94ff9e9397h,013070607a94b454bh,00000000000000000h,00000000000000000h,0ff968e96a0403c40h,0fff4e4e5ff847981h
 dq 0ffc3cbd6ffe6c6c7h,0fff9e5e5fffbe9e8h,0ffd5bcbfffdcd1d6h,0af5a525affb3a9b2h,00000000000000000h,00000000000000000h,0ffd9d2dad09b959ch,0ffa59a9effb3a9b1h
 dq 0ff5dafdbffbfc8d4h,0ffebdadbffbfbdc5h,0ff9ba8b6ff57b2e2h,0ffaca2abffbcb4bch,00000000022090709h,00000000000000000h,0ffeae2eb7a5d585dh,0ffb6aeb6ffdbd3dch
 dq 0ff989097ff8c838ah,0ffc7bec3ffc1b9c0h,0ff877b7eff9e9498h,0f7cac2cbffcac2cah,0000000000a010101h,00000000000000000h,0f1c0b8c10b040304h,0ffe5dee6ffeae2ebh
 dq 0ffd2cad2ffc3bbc3h,0ffddd5deffddd6deh,0ffcabec1ffdacacch,0aa898389ffc4bdc4h,00000000000000000h,00000000000000000h,072514d5100000000h,0ffeee6eeffece6eeh
 dq 0ffdcd4ddffe9e1eah,0ffe9e1eaffe9e1eah,0ff878993ffccc4cah,024151315f4597589h,00000000000000000h,00000000000000000h,00000000000000000h,0fffbf4f8996a6569h
 dq 0fff4eef4fffaf4f9h,0ffe9e2eaffe8e0eah,0f8dcd4ddffe5dce6h,0000000004f292629h,00000000000000000h,00000000000000000h,00000000000000000h,05b43414300000000h
 dq 0ffeee8efdabfbabeh,0ffd5ccd6ffdad1dbh,03c282528c5a099a1h,00000000000000000h,00000000000000000h,00000000000000000h,00000000000000000h,00000000000000000h
 dq 0341c1a1c01000000h,0533734376b4b484ch,00000000004010101h,00000000000000000h,00000000000000000h,00000000000000000h,00000000000000000h,00000000000000000h
 dq 00000000000000000h,00000000000000000h,00000000000000000h,00000000000000000h,00000000000000000h,00000000000000000h,00000000000000000h,00000000000000000h
 dq 00000000000000000h,00000000000000000h,00000000000000000h,00000000000000000h,00000000000000000h

.rsrc ends
.const
packedClip label byte
if RESO eq 216
 dq 0213be2498c7a0700h,092dc03ea320fdb54h,0e2b40b205f137e0dh,0897ba3c8e2d17912h,08222c1cf5a486e2fh,011247f310c931afbh,0f3e54189e85e3eb5h,0a30fdfe488895595h
 dq 0983f3d137229d4ddh,0a4b14159a80b5aa5h,0fe39897b63b53aedh,037a980a655f80b61h,0dc504d531d2f2ef4h,013a3f09ddc81009fh,0b55b93fae9f37867h,08ed926844420d0ech
 dq 086e44187540fcaabh,06f45de449070d959h,0dd17e04ebd0eba2ah,0c144d44f843b4f84h,0d5c7ebedc706f326h,0672034402cc5eea8h,091f8090cdc46f217h,0616c195d7eef32bah
 dq 0f79f2d1192b89326h,006a45097285b93d3h,062564eb5107e1ad5h,02ccb56b074965331h,06c868b6c009cc725h,038b931a83542ceb5h,02d9c8cf2936ae6e7h,090882beac5673000h
 dq 08fcaf4e83a8a4d6eh,071f1c2bfe190b409h,0d9bcaa6bd6b30232h,02238e941262e5363h,05fbd6c284ec7a14fh,04c072da4d46c76a2h,0063faf1d10a43ed9h,0fe6c3d38d81d5dc7h
 dq 0762c6923a13c56eeh,00e6ff4bc04a502eeh,04029d98e2de3b3ebh,0d45a0477ce4e705ch,0b28d48fadaa13e5ah,05e21ab662461c2a1h,043db84cfcb9ca899h,0ea942c9e24603357h
 dq 02e04236427fb043dh,0e1f627ee6bf13a6eh,0c36050819d2b36f7h,04b34784247d433e0h,0bd6ae17a2f25c033h,0536805fc45b548d3h,0dac92dbcb0c1c03ch,0758ed73a74dbfb9eh
 dq 0b3d1af6f389dbd8eh,09d3c5e1a2f1bdaaeh,027d00df5d40448d5h,03ae90b13179caef6h,06e3f23a082947658h,05069858ef91886c8h,09dd8836963735dd8h,0aae1e6c1e9271e1bh
 dq 0f307c9c7ccb9bd6ch,0a89d0bd6a18a8f77h,07ee57f9d215cd23ah,0b01cc808afbb04feh,05a38620474c58cc2h,02f41c3fbdafa4e0fh,0c516f338bec0cac9h,01a9925195fae2c89h
 dq 0c4de52fdd0c935d4h,0551653ed6f6f6632h,0c7edcebbd2f9e7a8h,0e4da9b79c3dbadb8h,0ce506b15d9ef6387h,0ea86d51082682cc9h,02d6a2c1efad73f83h,078673acbfc5cef14h
 dq 0c4214a6830e5805ch,074f7fc707f5a025fh,0f822edd97f8612a9h,0cc196d36b51132f6h,0e831cf27715df2cdh,03babb33087882758h,0b66e76bbcec08e73h,029046a032bd22ebch
 dq 0efb6bfc1d296872dh,0c5849abf52563b2eh,043971412aa91feb8h,0441f4bdb4e23c10fh,02db2a9cdaa1721efh,01866f3c1b41cd756h,088276621258444d3h,0ffc40170e29adfc9h
 dq 059dee813b4e9ec2eh,09b12bb913d40aaf8h,07c0caf00e3b67259h,0d4ab64f045031790h,018ea8ddb1e880a5ah,0c70e3f88f6a7775eh,0a96dd181ab0873cfh,0e2faf79637fd6240h
 dq 076c91967bdcb69f0h,0f4ebf282bf8cfc9fh,0bab443f1c0da6413h,011e6f6d6a24c51ddh,012fd01d73b40a645h,0c21f4be3281b0d06h,0a61dab3a6e40f947h,09307882733bde405h
 dq 08218965e16a446a1h,0a1e80777888a5bedh,0189517786ee0c4e3h,0c8f8590807e80b77h,0672066abcab878ddh,08278c5cd66865ed1h,03cb74bad76a08052h,0f340dfdf7f08ceffh
 dq 093199ea7c32a506bh,0e04b61c780b6a874h,0f2d194d982fd38e5h,0ce6292755ba25635h,0e5bb8484f49b9146h,04a4109fca0e95c7dh,0d9f60f785352fec8h,0c9275e1e6d7e7276h
 dq 00436d91211d07c0ah,0c7bf2f973b46c29bh,0dc1df867a51187e0h,060a2a297596a992eh,0be9cb78b7975c727h,0f7c52a8670e2e82ch,08f377069cb76ef45h,01ef7b425295b518bh
 dq 042b2c0803ad47886h,0c05b8e02bb5cf8dah,0c5c7f0a6062206f2h,07fa2d849adbcf55bh,0d507f960c02800ach,0050a4c44e65b449ch,0df554bc868e264ech,0d899fbe2d7600a7dh
 dq 0cdb9adf5e3592021h,0d58ea1c802ce596fh,010c4eca7d154a152h,08e60d30f9333dc72h,0d0099e6d6d1f57e0h,04e037c1db52e2500h,0a4abb8548b79bf3dh,0e60dda7bb914de00h
 dq 0490afe00a2828c32h,0089d23c7f8dfabdch,04ca54598bf0dfdebh,0f4821380b78cc19ch,0178709cc1426ca40h,0d1cc20cb612074cdh,025e59381ae86b0d2h,03e3b7bbee01ae923h
 dq 019c3ad2b2f46b6eeh,048177d32dd5771d2h,02f3dddc4cca08f79h,0da4809abc4555ef4h,0154680ca20f00238h,0b8507236de5cd341h,0fa7409a2455a09c6h,0f6b8c15d533534d0h
 dq 07494c370d3493e78h,0251fcd34ecb03221h,0da68f5d4428d9f40h,098fff5573164b979h,08523357763de6434h,0ab20cdd5e9a445d5h,0bfca7be78e905e53h,02d65efdbfb9d7f3ah
 dq 0642cd1b933ae5189h,0c5ea9bd026be3319h,0944040df47dd3d0fh,00db335ec4bbacd8ah,0e8e415d88ea5a77ch,055568bf56bec27e5h,05f8114af20ed70dah,00ae2a1f76f630a94h
 dq 0b4139f94fb222e62h,0f98fb89b8591f0f7h,026229dde430c5b65h,0f769be9b3dc7c117h,048aebf50337a1062h,0d2ec5bd3a6e390b4h,0b783991dfe2d8559h,0514079c4e4ce00e3h
 dq 0dc249bf72c3a9952h,0c172f04163885cb5h,0f152f33f47bf3beah,0cabdd3237760e467h,00b3e792ef98390f0h,026cf2c45e2af24fah,03a8d26b5cfa9f878h,0bde8ebb12c95221fh
 dq 0fc65e78c5ada9eddh,06e5f55f78b2d1a29h,0f766f0f2885d3643h,06413898651aea681h,0c0b63a70b8169996h,0f66f64adc990f00ah,0e4a29f5e8a86cd10h,03d06e25c2752c710h
 dq 0cc41002bd52af8fbh,09b596ce5317446a5h,0fd1914cc7305fe3bh,0c980195794cf1e54h,0593e9c1ce2fe272bh,06833286071dfe635h,03bb5deaaf532bc2ch,0d503a56ba812c07eh
 dq 0ac3e8fcc96b6007fh,000ecc85de575d1e8h,0652be8a26fd26711h,00b778f5c03c66e99h,06c18ece7faddbf2dh,0c9924a2f61b0290dh,01a4c843a4e7a78bdh,028a18a29ad11320ah
 dq 019b9bce48c31a3b2h,0fb17a75fc44fabb3h,02fc0a814def15a23h,02162eb134ac0926fh,0a80ef27e995bb14eh,09478a279ddbe24bfh,029efe5335a22760eh,05172345ebcff411ch
 dq 071f609290c0c209dh,0bdd933f5f06193fah,0b5687ae92b1c4dd1h,0245c2f98431a9411h,0b87680af37e05928h,0b5e714b07a77a1a1h,02ea444645dfa915ch,0fe5d26667567c989h
 dq 02ff36586fd7f8159h,0e6157a647e5bcbd3h,043c1b4be7717430dh,027684574b3c50eb0h,0646304b3cb8be1a1h,01a796eaa218ae7bah,013a2f56952c342ech,056d8cdc70f268d27h
 dq 0894d0bd8aacf6015h,08cc1c85d1ce29f03h,008e4b19a3ae79c08h,0f36328e38e51142bh,0d5bf3a41581c1d50h,052b4e54e61291b0ah,05ca25db470866a02h,0bd716a2f4804a022h
 dq 02be0d162e00ab220h,0bc583b60b18011a2h,080c62afff929293eh,05e190e08e23abea8h,0dba49d66aa5da57bh,086eb9da697a327c3h,0dc7ea6c98bb22515h,09eefdc382b3a2517h
 dq 0ba24950f04e8c3beh,0ca60a6778da5281bh,0468d06d203ec12fbh,08fbd5c4dd2be9f46h,0ac99152be7829bbfh,039a8b128909c76c6h,0f528f3b57fe0a270h,068171644c52f125fh
 dq 02c56a111850d6c57h,02765da0e4029b018h,0340a2004b4e11f86h,07a8fded2195717bdh,08b1336a213956d08h,00c978d78ecaeea0dh,0198013ac16430a6bh,0ca4fe4eaf654ebabh
 dq 0d9a8762d90ea155bh,01125b2469d9fe9bfh,0b02e23f1980e6e5bh,0adaf1e19da2b8066h,08026d018f3889e69h,0a2acd04ac0436eb2h,05ff867e51ad1fd29h,0f8b2c4e9d602c116h
 dq 0edcd81d5ec0367e1h,0b8c0fe355b71e554h,002a6b036555aa8b8h,000a217cac5807df1h,02a6d2acb6f979290h,09870a424314b2d5bh,018654538cf7b91b7h,0f869b1c34a13ed9dh
 dq 0e4138c061aba32ech,04593339370a6ab8bh,0adae6e1b5fb1a961h,01d520fb6dc55f8d0h,085694455853ace77h,0428076696743df34h,06cefd55285b15aa8h,0b4dbf068a7af8164h
 dq 07664490507284256h,07f777af3574762a7h,06eee27aebcb8de40h,040527e057224921eh,02d06bcdabd930b37h,0868fb252d0a2dabeh,06ff01b35a9c1c43ah,055f44a1ee2e5b4e8h
 dq 06f8e7424fc8c437fh,0a7836357132400c5h,0ea99a81190abfadbh,081b2ce23e5fd6829h,096b223f1b53ac814h,0c3d065a1ac8562deh,0c662f5712420e887h,0370a12a46ecb0b72h
 dq 046e7d336842293a0h,0443226ad4ac420b6h,0aac7a3a54c19ccb2h,00a2708553af86df2h,080461e62a941af74h,07863f61045f99df1h,0b4516b4fb90cb8a4h,024c549c59ca53c41h
 dq 0bfae69516bfa2900h,0d15b16be22c9becdh,0c139761c78201ebah,06dfe103b24a58eb3h,01e540e33e8480ccdh,0203e1f708bfc7f68h,0b01ad3526a239466h,074da0ffed91d7a40h
 dq 06a0c721265e1a2d8h,0685390c7a0f413f6h,00d9442b1d9d18d3bh,037a54e659c740e01h,03edc2fbccda30837h,02d23cb7438a4e3a0h,0e6d22e820633123bh,02167e6545ff2f523h
 dq 0b251647173433f6eh,0a014658c6225088bh,018e00288328f7040h,05b9720036ef91b2ch,0354dcab7174733b8h,050ab2d0b0cea7ccah,0ec8740fa440369d0h,0863525f62d9d8502h
 dq 021599c3af470e737h,0e6773ac4d1de2667h,042114828a6e98a6ch,036a06697c2fb1babh,0fc81cb80027cda7bh,00a3776cb9e8b9cd7h,0568c7c63128b5488h,0ba0154732ae088a4h
 dq 04fd60a69a3821ddfh,0b4623a40d883feeah,0375087ef14ebdf84h,0c90f3751f1205e0ch,082a06ecede2d5b12h,075f7751b99eb85d6h,0fcb3927be2706d86h,0ffd0f3e227da3c0ch
 dq 0b4f36e8fd8381ecbh,07d15255afebee582h,06d9e05dd421cdcfeh,052902d8b0a313aeeh,099d19088d9c86d64h,081db01163311f873h,0bd7b7d7e9a1eab81h,06d17a0e6208747deh
 dq 08e4eec8600dc6741h,0dbedc64599b4193ah,03d1d0117399e9d77h,04cddec604d5d5e8dh,099891ccc137776c9h,08bd0661e666bf9fch,0d8a5a75393edc9a5h,02d806fe4aa3ae8eeh
 dq 0d385465624cebd78h,00c126d903ad7bf7dh,0ece67d50e63047bah,0da98c1b20a70800ch,0a9d322fec481eab7h,06823dc04197e6a93h,0da26ba7fd6ed6626h,080946b3fbf0b51e4h
 dq 067312a42c70796fch,0ce984095c236d7f0h,0ec4087a4143bc497h,01f187ca54901b734h,0febd7a4a3407ab3ch,0e5dd45b2f30bf0a1h,0bf863694eb5c20f2h,0045a90133264d12fh
 dq 07225f60ba5f3d07ch,03aab19677c39d65ch,0d5a1bbf7fc977ee8h,0c0dbd0d2574f8e90h,09d94af5bf3a9e52ah,0bf1566466644aecbh,016da024684091275h,0ab477c2525659817h
 dq 029f52040728d0962h,04582d4b56b1c8c88h,074ecf3a9fc47c6fbh,00147ad02ce83f41fh,0d36d99213a836cbbh,0f6e03f43a61aa101h,0cfc149973d7070aah,0c27fa3e3e4262d2bh
 dq 092116d496e6785a5h,05f20636fb0a45cf5h,0b6ae6e966fe3a320h,0e4b4aa5004513e38h,04d3c59708c1214ach,08e45db8fd2bbcba4h,01a17211f59b5eed3h,0001b1920d153bf6bh
 dq 027891ab7b37202ffh,0c294ccc73b8e6b78h,0d28828b7c3a39eeah,0e1ec2b2647c652f1h,06148c1c1b428a4ebh,0ea79c6e2f40d6877h,08be05a73db5b68c7h,065c0b07ca698d42dh
 dq 08b7c82620dd318c3h,0603f46fabb17506dh,0f83224eec68cff49h,065e2e343cf07817eh,0a264164f1a632796h,06bb975676784d8fbh,074b93457277405f1h,009e60c19821f1e90h
 dq 0e1e8376c7c0d1297h,059941370a6202f35h,010f7fe563a9a35fah,015636d8e496c7342h,0f5d14c8e1a862d4fh,0ff099c199d477dc0h,056b3d36c34094136h,0ec323b685ef966f2h
 dq 0f4f0fb24fafaf641h,0ab39b58fe6169068h,0a96b071c2e5f56bdh,0bd34cf91dfae25bfh,060ff1204648edd12h,0ef5d6ea5ac5b51b2h,06999a3ce8a1eac32h,08e92943b04e177f6h
 dq 05afd5d7d0ca63231h,08f016b828382379dh,003e374f722d11b8dh,0ab61f36af28286a5h,0d179a6c0782fadefh,048ef85137ccb0423h,0361361db5efc77a7h,0092135b680c1cef3h
 dq 06f06a4cc6276e22bh,06eb6de388f3eece0h,051c457975bf94bf9h,04a5043929f4c0d24h,033f9b7862ecd0ccch,05dd4f2ebfa800013h,02fe54fbc50d41a10h,0184b907b54cb7cbbh
 dq 03f5cba340fe9f281h,0814b3a08ffccd0cdh,0486c74556ed5f62dh,0ebea996fd898181dh,0974b66bc21a27eafh,0afc46e5fe021bdeeh,012662d8e57d93b12h,01a7830ce732f8b6bh
 dq 03cd0a34c9de0f21eh,0a51b5844834fbe84h,0d2b641a69032020eh,04eda2418d2bc339dh,061b0be567a7378eeh,0fdc4a5946d2ba51eh,0a2b81fec9f5341c1h,021f2b67518f0773ah
 dq 0b2acac57f9ce575dh,0c989f77b5a61bb5eh,06bd9955bd2f03936h,0bc3cd4115ae531b4h,0e33f9ac09fa52d93h,0e6353c5a883a6775h,0d5f2561408f929e7h,015c3f743ff9266a9h
 dq 0357a46f93930eef0h,02f5155257eba4967h,029cb0c9c315267efh,03e0fb9398bed4415h,00018daa5d74b2ee7h,0bc670aabd3040000h,0c2e2ebcc5250a574h,03a78d01c9b839651h
 dq 0a013ccb4c282cea1h,05f6a7d0bdc41eb1fh,05760c8433d2a2f5eh,0db9c8402695729d5h,05fb0d6eab0b910a2h,01360b07bfa69333eh,08ad19c70bdbb6a64h,066c7ee3f30678769h
 dq 0ca69fcd5f0a1434eh,0615b8af7b68a3a62h,0aa94b136b383d21bh,0ceae0c7c7b26928ah,0ba12e3f14a54c58eh,0d38f6f314a1c0de6h,027be3359186fc933h,055ba2d92cb872dc8h
 dq 0e21c6e4b1485aed2h,0653a8ef47d89ad17h,01cc819b3b10f7b1ch,0cedd5344022053dah,08d9449bce37d477eh,0abd9697b9046c3d4h,0c30e8b67c037165ch,0edc0e32dc85f06feh
 dq 044c67155abfb8c33h,07581599ffe5e8b09h,0193594c75138f2a6h,0c0ce11b5e7e37444h,053d45a217c4cdeaah,0235d79f89af3629ch,0a814ca528a7fb582h,00e42aa4b0504ef5fh
 dq 0d9c1253e078cc2b6h,0ad8e00548b65692fh,03d91b78f6bf71221h,0fa2e3bd0417b5626h,06fc84c9a39d2d433h,0f9ad1565981533fah,0e7591a84e58a29ach,0e7d1d9ce88bcca4ch
 dq 08b25caffac67831eh,085850e651c6a52b5h,0190d1b21a4890a76h,08a3f50ce50a4855fh,0312e926138a8248eh,0e65dc6b22ea72fa4h,00bcb8389b523e568h,07283945dd5ab7ffch
 dq 02a4fad6991926c6bh,0bc6235f52056282eh,0379498a783aa3d5bh,0f0393c4f937e28cah,003b16ecc75db513fh,0dc9accbc8a7765e8h,068d7e9787c08340eh,0a21a31ddaf03bf0ch
 dq 0958f89f75530944eh,0e4267149c5014c13h,00d351a50bc08b72ch,030c6217c6a07f73dh,00119244e11069461h,00f32366f2f2f2f1ch,0effdf6bb20c03b4ch,007db7b16eb315b97h
 dq 07823dbd072b6d1eah,038a717d26a21181eh,00187abae6d9d0e18h,015550b50e62b73c2h,032b27f1c2843fe00h,0a851a3ba68e6c896h,0d821c02eaa2cca75h,00aeee06207a18999h
 dq 0296a019be729e4adh,0aa45b824fb6386e4h,08018522ef91f01dah,081a6d5dbdcfda97fh,043fa708a3d2bb29ch,004486dd65eaa715ah,05da1e0ae50f81dafh,0dd6e824039c2f95bh
 dq 0c2a41447f3405a7bh,036f31dc42bae0389h,08d735e51a92570ach,02b4b9b27df445375h,0a4709a70c58d953ch,0cf8f63c10e79ad8bh,0cd08c6704a829098h,0f1b9806f46ac5451h
 dq 08535286e2b5d02dfh,0a1b81e26f526c245h,0c8f39e1972a50d8bh,051dc709700bc3656h,0ae2d0f611256ef07h,0c04063bb26a9b32ah,0a3c3f2bfef33a98ch,06c669652be014b51h
 dq 08b572aaeaeba0839h,0f7ca611c0cf8838ch,06d274fba42f24c2fh,0f9411fdf00d81987h,0d05fdec43af37458h,0e1049ed74fea3444h,02776ff2e9e048f05h,01b6e9672dbc9e19ch
 dq 0bf14d8e486fdfc48h,0ecdae50a566006b8h,0a5de2617591d2060h,01257aac21e64ec39h,0ca19a7c0b6319225h,0ab0ff3ba061dca12h,0145378653caf5a73h,0332cb8509921465bh
 dq 00d96dc607b3de34dh,033ec8a439cbf39b4h,02ab517321fb5c94dh,073df39d042d02332h,0e80200001a7a47f2h,046a97929529b618eh,047fcf53b69fa744ch,0a04871beb4195401h
 dq 065770732f965445ch,064978c7e569d3624h,0851a50a4fa6409d1h,07f82f7ec2e065ea5h,07342c04c5afb6d8bh,0e7dc9c55e8dc7787h,0123d3bb76b7ad300h,0a9c2b0a979df7adah
 dq 099dfd89632ecf60bh,0618fc2695867e950h,0117bae90720a86beh,08a5dd283d24b7340h,0e09247f69d06530ah,03ec07f7ffaeac3e8h,0e290487ef81d565eh,0be8fb883eefc7d0bh
 dq 01890754138e6e07dh,0f78448c17709f815h,0de7310961492bdbdh,0d20f31cb8cb73263h,0c56ccd6077450c1fh,0d2fbafac2426c1a3h,0085ec33784f52003h,0f530fc8baa2c47d8h
 dq 0dfa7a4fcf4dbc1c1h,0af30d881d72199d6h,0192a0408cda6156eh,05d40dc94b4cd4922h,08924a894b12825efh,064ee23269a67a1adh,0a0daab8b880a42e5h,02b64c4bf63d5af51h
 dq 089265b8d80118570h,0f22b1dcab89454c6h,0560f61d206bebcech,0bbf145ed216e3cb5h,048a4f903f0d6ce8dh,0a331a074358eeae0h,0e2de441e37f6ff52h,06c2dee7b04c6690dh
 dq 03bd0f27f643ad299h,0475dabc0f9c779c8h,0322b4770e194bad2h,0495e341220819caeh,0addec4a561da15dbh,0e4e9c37f2baf3c1dh,0446410600c5764bch,0ae7fbec060beb67fh
 dq 05e3c4ace8c2759d1h,050c5fcbdcbc8ae44h,01e3fe175a328c40dh,019ebd49a618ed2dfh,01f34f18905f87bcdh,093eb28f6bc793c10h,01216fd1d65ce1556h,0a1807701053b3c25h
 dq 04ed76b9ea1208a5dh,0bf77ce3fe5fc9116h,0419416f8ca4d4d7ah,0b3513876e8d91c6fh,067023d7dd572430fh,05dacf8cd2c2fa177h,0d83ef760106a0dc9h,0bc2dd9615fa21016h
 dq 0602fbba8165579dch,0709024dcd25611ddh,0acf0ce9aed21e865h,06b15f122c8210762h,0c140c4943248ea6bh,0b636a37a807c1b5dh,081b44f4bc00fd7c4h,0a4c5c200b9276dd0h
 dq 072de7cd9b402bf27h,0ae43ffb6bbc8e4f1h,09743240443e4e3f9h,0f8d872d5b76a0806h,0f95f9cbf4e148b3ch,07dc56e804c4f1470h,065533be35d66fc62h,0bd4870389156ad8ah
 dq 056f5c45882c5ddd4h,0b81baf87e8531436h,0a2e74ffe9818ae0eh,0ae21a29587f64240h,071ffc9be1644e4f7h,092831924db5f4b2fh,06a871a1169a7c7b7h,00674a0446f017adeh
 dq 0c61d8b85f6f17907h,000712396fb8e13ebh,0954e9ea4b9bf5b96h,0a5caa1eeb6166c79h,0a545183d254a3eb8h,09c478b0e8f7530f6h,0ad0d92b8ee2aede4h,0869ebb560bcf5cf7h
 dq 048b47b44ce5962aah,06dff29e0836e6edbh,0300c3323672ddab9h,04ef259b178fa0b2dh,0bb5e539904b4b7d0h,0e594b3d4355b184bh,06ec5d1f5dbed10aah,079727efb40e7a474h
 dq 0c3f10290999380bch,0f01584003059fad0h,0faf391d71e966f5ah,097592c938132aa63h,020666fd1cd850702h,02bc523f8080ee715h,0cc61046fb7143dfah,0892c61a1e8dc2d08h
 dq 08e02698554ba3153h,023eb17ca453d468eh,04930825476ef95ach,04a99edde65adf657h,0ce48ee3eca3e1b6fh,0cb4263b5fcb5cf55h,06285841e4ec54d23h,0182905fa2e429110h
 dq 0e225a55f69f08d2eh,01fbe7b9496f6b6deh,000654c7804ed96beh,072e46ad837e996b5h,0c25e351462244dd3h,0d722407d6210b292h,06d08137ee5bf5872h,04d2a320924629478h
 dq 05b4a13f2a8eaec0bh,0f6924f9cfd8ec93bh,02837a274c058048bh,096304d3f46f3293fh,0cb73aec743497f01h,0795549faf63fcc26h,091ab537ad71d1202h,0a437b2b532fb5a83h
 dq 0ec64e5943dc93097h,0512689d6292807cch,099ce0fa8c2f1163bh,0a714688b2647820ch,0184af290330edc56h,05898cd7c0801016ch,094b533c6cc4014e0h,0c7ea3e52235f98a7h
 dq 0acc24ec764890ac8h,03de41d59726f19f6h,054febcc3cc4c3e7bh,0e58b2179b698e1bch,03bf5c3f4ba687949h,0bd5a3c6258c8d410h,055ae6754834bd4ffh,00462037a5ff925e1h
 dq 0d260d48f8b3821e8h,0f95e6ede83c07536h,065e7f5f4c8425557h,0c4507e8967583459h,0d6cc6a6107702653h,02052e1c54224b41dh,0786968a18842db1eh,08cdb001b802d5004h
 dq 09cae12a63e7610c4h,0a001027ad931cb27h,0779cbaa8c61e72a5h,0700dd468e381a207h,0835f74f9d9f39bfdh,0e7c7fb77a219d658h,07d5006473656223bh,0692df27df71d4a20h
 dq 0b5c8307e32c36c44h,0a94712179605f45ah,016bcf63d71e8fbd1h,0de5e05940939215ch,0a4b3d63fe9700053h,05f410a769f57e833h,043ad55eed3f15e2dh,0868a37a6bb60fac2h
 dq 0b017b8caa32187d4h,02895166293816b7ch,01c6c47d786663748h,0020fe161f3951de2h,06ac5bab4dab9d25eh,0aa9180f8df41ff63h,08c5fcb681dc72eddh,022a8448e49215738h
 dq 0c24e12cea9be3a93h,0e0317e3d6b6f1fbah,07045d1c281f8278ah,076580c0fe35b3ea3h,08ec9ea0a49e46785h,0161add223f93db60h,0ef7c5aaf59857b0bh,07f55b915a068f1e7h
 dq 064153ea4c4b77c55h,06587865cbe7db1ddh,059148244e9d48daah,03551831780f17655h,05851b240965046f7h,0830e89bc191c3858h,0cece36fbd775e2a6h,04a379e9cecbae66bh
 dq 0235725d5fb7ca281h,084d2dd333316f37dh,0c4b4f6eea3af8a77h,0af30b52cc2ceabceh,0de22b0b63abef0c1h,0ae8bf2b7f7e75c20h,0a31a274a444201c2h,02b2e3e42e5214d0ah
 dq 0c8930ac2f99191ddh,0823ed16838920cf0h,07dcda249efced25eh,098ef52ccb1c96600h,0c7df0faf6d79a614h,0fdc0e61498b9a57dh,0ece58da24dae0dd5h,0a4b0f5d578f80194h
 dq 052be6036fb9473b4h,0895e43b139cf4150h,01afbee47fdfddccdh,0bf68b236daeb67dbh,0c2b436b5ce8e7154h,0c1280f2d8df0e395h,082fb4505a09fb736h,0856863386621e018h
 dq 0b4f91faa589cbaa6h,0c6dfe39fc2ac737eh,066c0d48533097984h,0f2a942a5159310f9h,0cd8d3ce05f7415a0h,023229d62a36cb1f9h,0a71a53ccb50c81b4h,09b86bfe688c1c86dh
 dq 05a17b839d50c9aefh,0cf1c5043fddb5f4dh,0572d08096f9ba9d3h,046ed839e9139052eh,0977fa4557e07f476h,0bf161d83adf5e9dfh,0cd10fa82ae18c69ch,07c94ae4b2ddfbee8h
 dq 07e190e78f6d21b60h,0966989466d3ded09h,008de4cfdde2255a1h,0060c5e0684bb8b46h,0de6e88570556768bh,09fdebf2bea780c40h,00f5b561370421f36h,0e05008ca72f03dadh
 dq 0000000003ae5c8b0h,0687e6bef1bee6777h,0d44ca97eb238cb79h,0fa55b463f70392cch,02f9378a12a71a95fh,050d7e75436c73321h,09597ff7eead59a98h,0b4966db3422c4752h
 dq 084087df764ed6fb3h,0332dccfb96eaac82h,0fb52190ab901f659h,0a4998bf3c7172ab9h,02666b29ae7f38518h,0837d7b784a5e234ah,07393c7fda39cc825h,0033a4881c6211a10h
 dq 0dc37db6a442b9a5eh,040d4c94ed44d3425h,0cb833f60a9f87390h,0a1f1ba107a48d9efh,037454665108e480bh,00bf0e0d44d5ffad6h,0b1367a82a3a0a3f3h,063e065828ba66b2fh
 dq 0b9e4a66fcf1cda53h,0bef922fd624cd0beh,0fa9c1fc55e6b85dfh,08c6b27f0ab6ac33ah,0746b9cbcb50ffc28h,043d888f81b751a8fh,079c273df616d3a5ch,004a1316f63664c2bh
 dq 00d40d4cb3e1c373fh,0e17a9936cec27a36h,06ffb1cae96fe13b8h,0afc599c0b256968fh,030b53e4392777b77h,0ad27f363f558cb46h,0c45f168611ba2de7h,0978f35b7efa866a0h
 dq 03d9558924b3e9c25h,00b53b717e4fde76bh,0a9b96d69594a2042h,01cb009b8cf15d340h,04ad60658020402a1h,06b6249f2576725e6h,04a341d6ab946e100h,0d617b455bcdcf6a2h
 dq 003c5fcd434f34472h,0831cfbda107fcb38h,00aee7f451b6d8759h,06ba3b378c3afd9e7h,0b16264d3f595c657h,0e7ea2d518cce9347h,0fc6aaa1aad93b051h,0323dee4be7d63c25h
 dq 0efb1bf7014eb6da0h,0ae8f5459f1276ac3h,076dbf0c8fcb65229h,0b50dddf1210be0cah,071b07abc932125adh,050482882339f8eb7h,0dae1f161f91011ddh,0f57b720a2ce8a469h
 dq 00668197b31eb53b7h,0822ce2fbbade5a86h,0b2505f57525e2d27h,00eb2d95a015c784dh,000360675ab5564b3h,0d463dc3c84fc94bdh,00d3dd3110213b678h,0db01e9525ffe4e3dh
 dq 018b4780aaf507c82h,0e41660b566b3bfdbh,00ebeacfc70d740c8h,02cbfcde430026c15h,0de0f1ae41b3f74b2h,02ae4aae55cb7b13dh,008702042d9b07462h,0547d12f056d0d6bah
 dq 0a16b57dffe253a8fh,0030836b94b1f115bh,0789bb7122ffdb2dch,0676497d81d2d0f95h,07fc1d7d0c37ad313h,0ba724a7aaa3ed3c1h,082a229ffb021de03h,0ab6a78842ba5b3b7h
 dq 005ea2a507756c86dh,025484b93cdfc4016h,0ac150d4eb170c247h,052a441e658fa6ed1h,05249c5cb3018ef2ah,015b42f6a7fa50c5ch,052377b1ff6d3aa0dh,00e0d7dc1aef24cafh
 dq 0077229f811275a6ah,09639bead9b2ec24eh,0762dd95849d0c69dh,09270cbfaaac41ae0h,00fe4c32fc62a6abbh,06e1a687a40820743h,0c9784bea3f092395h,09224902bf2784922h
 dq 07b4b0af81ea8c2ceh,0bc77e12ba71c3453h,0e5015dbf04c5642fh,0d7b33cfa8293e317h,03cf5ff330128db6ch,0de817f24db5de87bh,025755da399ef34bfh,02d1c04c87afce61fh
 dq 04744cad75b8032dbh,0ddf4e97bf2b15f94h,0d5b1d478318e0f02h,0a09d2e249b683f6eh,0acffb8e49e049c62h,0469ec13044921a62h,06c74f36516ff61b3h,043f5f8aa475e4c76h
 dq 080385dac5c9e15dah,0ee498c21ae773543h,0556116538e289066h,09eb92968dc089568h,0d7143346bbb55725h,0d0837c56dedc663dh,01e2c0fac2078f8cbh,05b8684c4647e1f78h
 dq 0b6857a4231089f9eh,0f92c7f786ab2a398h,0fcfe7ce317e55321h,0568b36f2b2dac563h,026b236530942fcbbh,0dee128ce99017b37h,0d892fb66107f55ach,0f5343372cd10a2e8h
 dq 0e19db5c7b3a1d76bh,07b97086555234b53h,0e37b37363cc9fb20h,05963c062e8ff350dh,0df34391146fae900h,073a775a53d2a091ah,043a8c9985e6bf71dh,0c2a02478ca74f7e8h
 dq 0b8195cd81865aadch,01b52e2382deb7a79h,09e85a7458e0b1cf3h,04e26581fd6dddec1h,032bcb312554f65e5h,059bfeec5af752e1fh,0bc5119c7bc1a72d7h,0812c70a2bdeeea87h
 dq 0d4cc2f05ab04fcc7h,0358ca1c171b599ach,024451613d9083186h,0cecb42f989c6cd37h,0f04d49f19765559dh,0d55dbc48aeb41ba5h,01b80ac285ef99f6ah,064d3d2d0b4d3e59fh
 dq 0878e6df5ad13a2d0h,07229147efc0ac6b2h,0d121d3008b029a1ch,0e6891769c4ed3392h,066355ab8a008fd0ch,0a6608f9c0e83c936h,0c7818a5798d38bc2h,063a7d5e0bbf068f2h
 dq 0f04e268d7b5eb332h,0b7e9074e5c21b44ah,0eca356cae016ecc4h,02e90acc214685aa4h,089649d6ddfe39df5h,05ce5429b331fba64h,0ea45bdc79eff564ch,0bc2ab001f61eef7ch
 dq 01b94ef526f7755c9h,05819da65d8f79204h,042979f7490753bf0h,009bc0807bb3c0c20h,064aa104bb026eaeah,01b51dd01ea7cd6e3h,0ba6c390f856cee94h,09fb35d6a0cb61a02h
 dq 0691d6417dd0a731bh,04e1c3d16b2765085h,0e44ec84fc9ff410ah,08794ca8eb4969893h,0469acc26b0588705h,011f425a0f6aeb64ch,0ad408bb876542355h,0f625ca94e0a99f93h
 dq 0bead75c558c822eeh,08c879ce40efb8bb8h,0df37e2484652401ah,09b0d4283d78c62c3h,0f080f3a52b975144h,0d716bbffb65a0510h,0fdadf6263d931205h,0a2a4348e640b1c3ch
 dq 0c0dfd9fc1787b0d6h,0e329e8df11ab9fc6h,0c6d558b459753a74h,0214d0d43c1c6f845h,0bac893f62d5427b7h,05af8d8d78b4c26b5h,09b0699764cbdce9bh,08ac1e8eae51ca2e9h
 dq 001fee738d6cb8e97h,0b03dcd616c326f0bh,068b4ff52d48dc509h,0d58ee2e635ad89d7h,0c4b728c19e9fbb78h,0ec473f5688a63cb7h,0b4c582b1a58481f3h,0b68717bea2e1ad42h
 dq 0cb1b9090f1d14d73h,0cfb88c3bc0146eb6h,0935c6687b0049806h,0a3cb2a5c937076c9h,0c0ac7eb4d45b97dch,04153a28992f71d03h,0bed6197afa444728h,0169249b79916aaf3h
 dq 00208b8799af15114h,076656615bb0eeab6h,0d1b20514ccbe7864h,00c863d542d6ce46eh,0fc2cf3386affd9dch,09949f496a9eb1d88h,0a555b5164b1e4f0ch,0ac23fa2afc3c2734h
 dq 06ded610c34c7d6b8h,0dffef449e5a88405h,09348d8d89cb8fe4ah,0273a71f9730af415h,0823201e29bf4437bh,0b8a9df628115481bh,051aec7bde560a8d1h,09c5c98775806d67dh
 dq 0560ebc9f295ead56h,0ff5877d23d86b893h,04d3ee9992d18f7b0h,049691dd67b947c15h,0931534176f380c05h,0afcfb260d437ac73h,06849ed001af1ba7bh,011db1b5a92ae2a43h
 dq 038945c6a49be0b22h,0b3377a797bc7d6cch,043f8106f89b1b6f7h,072f34ac64f378bb8h,029fb966e9a806dffh,0afc1a10a1120ec5ah,0095513360b7f3337h,05a9f5742f4899d58h
 dq 0b2a16c27bfa6d2a4h,09ee043cdb861721fh,0e7e534ab9d68b4e9h,0015b6edaf7345c4bh,02dc7b4814f9d35d5h,01e52e8807fb6e672h,01b0a3c84ad46ca4bh,0847d2e86b8199bd2h
 dq 07dacb993c5cffea9h,014caaf51ce2dd10bh,08f36c7338fab9863h,08c589643c44c11b7h,02d32749202301a57h,0b0ec9c15e40b79c5h,062222066e56feeb1h,05e3ffb0795c72ac4h
 dq 0b0cfb110d88890e1h,01843eb338d834c96h,059a1a19d6dc77e90h,01d0cb61f6f39bb09h,0610f5ef37f520833h,04c6a875303312b31h,05b0a9240420d7dcah,06b73c4746e86907ah
 dq 08eb6eaa5bafdbd73h,062c34cd1c951a04fh,064ad4557058014ech,05561b97bbd05da80h,010c92f98ce6c1465h,0d620bdf42e239b25h,0233b0247c13ddf90h,084f11c9fd57f52bah
 dq 02a1fd74fa9dffcbdh,08bc9d17461dd7932h,00b82ac7fdd476526h,0f86f738642af2965h,046701f4caeffdd65h,0b765e53b81dade96h,093be8658103b9b0eh,078faac888ccd60b5h
 dq 073ebc1c6dc95792ah,0587d6d63be243c13h,0596c22d07d57ee3dh,0c130343cd52abb7eh,0d7614bfa0dcd0006h,01c31e761d532ba21h,0447a8c74e404462fh,0daa33535450484ech
 dq 0c730693fa49fd82bh,05cb1abe687f862d5h,0150c4d4739f773b9h,0c64efbbd8fdcddfch,003216fd35f2810c4h,0c0902d7f4b5e1f20h,0f29664d3be2851d0h,01d4b477a209a45aah
 dq 0d9a817804473da0eh,0dc912b67f05e9f7fh,03779c8938a598c29h,072f44e77c267dde1h,0c6265a6777c879f6h,06d71b1b9a92bbcd0h,0fccebcc750a5167bh,046764386b4cdbcb1h
 dq 04a1a16eb7b7a35abh,06c49bf9a7e849dd7h,07ba6ba28ffe42069h,08d67263b905acde7h,0a529df64f268e823h,0bfd49f8c4ebd3677h,0e682d57005af09e0h,02f6e4761e35c1e2bh
 dq 0f58bd0c4b1ef03ebh,0a6c26d416281f01dh,03d3a93e5d14bb186h,065d8c33641222479h,02be0e91b52b9609dh,003d295e8feba742fh,06922925b1a1b6d57h,08ed6d61a8ceed45ch
 dq 03aeacd132073dab4h,066d46afb0d489ba8h,00451e24537096698h,04fb44c25044483b1h,0be09f4e08dffedddh,0b9441828d8c7530eh,074844352006f750dh,055bd8ccd29d86f4ch
 dq 0b7d5bc8316116267h,0dced9a2fd74d9098h,01a5478b61262bcaeh,06d7cc231cec14ab1h,0a0338872ca51283ch,09347b20d325e6d31h,03db268d47cf0f103h,0340129fd777769c9h
 dq 0351cfad657a3e659h,05da054d81f5a636bh,0b82e8c6bca5273bah,0f08e5ac1aa9dc641h,053f239332d09bed0h,0a357d60f52000060h,0215e6a263c349db6h,010582245dce532d2h
 dq 0619999497d3a8f80h,0d4b8fa1e93104722h,061c4dc5b3b7cea9dh,06741cf88df8577a1h,0a6cf3e925300c72fh,0c2a8d9bb3d23509ah,025dd868d1965d953h,063b609a197dccf90h
 dq 03aac6ff88ba6bcd7h,0b418b5216c4143afh,0f61655c56c2feed9h,0af56cce43a1f7fe3h,00cc67f130ba0acc1h,016578d4f3180f52bh,066b878c62fab9ae1h,07f3105c6199fc762h
 dq 06742ad7397aa5a0fh,01b9ba047421b7c24h,0c476fe0c6f10aa41h,0c8356711f8f7cbdah,0fc071988f9d0506fh,088e1057b085dd94eh,02c9eeaed34006f0fh,0b098a4e0d109a349h
 dq 0f3e7761e9ac2c02dh,0635c3c6db6f443cah,0233cf17fb31e1430h,09e74017d7b0a5399h,00d99bf60a2150108h,0e5360d2cccebc45dh,08b2f65763288cc29h,046258478c27d6300h
 dq 00e06e36162a3e1beh,0db25f45e49a0d2a6h,0dbd9c2e60d2d9136h,07fa7eea9d4f8918fh,09b5593dc590162b1h,00597bd8a9671c9d9h,0205f52427747ac75h,0628774785c1f2d7ah
 dq 0d4b42bebd00c80beh,0c5329c466116ef53h,09bd599113e96a7e7h,044531b6d87bc5235h,07f82ca60862365f0h,0bf916eb20033ac97h,073a2bcf9f5c6b1adh,0f1e1e93da4ccd58fh
 dq 04fd54d179cac66ebh,0b1c25d2695d9c497h,0f16685dfc73d97e3h,0c1ca92ba83a343bbh,01f37b2bdb839a130h,0880926470237d291h,07abb212b478d85f8h,070abef32fb4c4a27h
 dq 078262745a05b5292h,08b6dcceb0485eebfh,073c595650c36ef78h,0ec03e3b5e19e10b0h,00a0f52fbc32bb411h,02fadf6104c0372cah,055b4fa6e99850995h,01430e670d24bca8bh
 dq 0e6a13d622d3d497dh,0f4fdabf053430939h,0613f3613c70718b4h,03f7ff5fe55c96a7fh,0c4cc358a9049ffe2h,0e707e212ad87551bh,00bd13714f560f934h,02ba829cd477b05d4h
 dq 0d3ab0a7b80398e4ch,05061721a47b3704ch,0e696cee691e37084h,02b2dfdd9586b17f9h,0f3fd060724a00c21h,0d930306cabf28854h,070468b4a63cd595eh,0d7ed2765ab781d19h
 dq 09f16bfbc5b2ab338h,04305726d8732674fh,04ac79bb3693d0d57h,0046b7ff1f55fc997h,0e618885773e65095h,0d71c38b07a0d8e47h,02ede77ad30df2452h,00961c9570c2299fbh
 dq 0fc058cac430add3dh,01001b863ea866869h,00e3e87a00ef8c3f6h,0aafdcd28533adb76h,0fc635e2f8238801dh,0641a6616b7fc7685h,02fbb6084dd3ce73bh,014048fb288cea23bh
 dq 0c61aaf203ef64a5fh,04f035821eb7696e9h,0ad34320d4b7e5d82h,0832fafd2a93b32dfh,0ce06e2a6e42903adh,0bde46a1b7065e7adh,04b793fc3e8de44a3h,0e99d9275b0530b96h
 dq 0156aa8da2232d01dh,009c064ea21935f94h,0851c55feb2720f08h,0244f6b1751459253h,0bdcf67a226ae8996h,07493ffe2d809d6f1h,03f8352547bac3289h,01873095b49833961h
 dq 02119ebcf51fdb3c6h,05d4f96959686c436h,0be6d05f20887a065h,0f7f9251006e67972h,025b7adc9c725d924h,07fee10972d089592h,0509c4f0c7a1391bfh,0789d9b6a41004e9fh
 dq 0b56f370edd0af596h,04920ef28de4fae52h,00aa889b6eb5e0a38h,0c5548dceb2968f1ch,05d86185ac6ab89cah,07b2e1665d3f06c61h,056c5031699111018h,014c40acbbecb4510h
 dq 0aa8cafa2342784e0h,041ac2294dc05da95h,0bc4f2d7aa613b5f4h,0457eb72427426f33h,0378a30eda4a21748h,02e0649b9dbe617deh,0afadcaad2d2f6418h,0337c039113a64244h
 dq 05aa20053ed03d47ch,0833b2b50046d6b1ah,0a42a89c1686f7c5bh,0fa41c49cb6ea34d5h,04b26c98db402d285h,05e24d628651fd5a3h,0aa4af5a9702a7f43h,0e490e134c4c20866h
 dq 08148cd9c3de031a0h,0c0dd1f49d6527af9h,0e683a7ddbcfe545ch,03c4684546ed8f07fh,0f0961e73dc672041h,03aa909318b575e1dh,09c1e6750e2e74a90h,0d3312b189d1c3c2ah
 dq 007e80517052f44e6h,014c0968da7189b6dh,057e87ef47ac91b12h,01dfaac6802ace1c4h,0fd3dad003e7eba82h,0c249ccec580ac497h,032e538c87c30333eh,0214f55351b8d01deh
 dq 0c64dee17256cf534h,022d7a329bcdea3a5h,075b8b19874b34fbfh,09eb973935d438064h,0df79506a6fba37c5h,08f7463180394307dh,0d0d299b8f997ab27h,0859605811bbddd3ah
 dq 04b0e355feceedb19h,0016b66f8f066a198h,0c0157247546de62bh,03ad816b34dc72e12h,08cd6d953ce649584h,052f9a4e7df14f1a1h,00d1f1e509ce38de2h,0f8535868f5e01e7bh
 dq 02aafbadc9b3751a5h,098f61943bb0018d2h,01ae06435d1464585h,038d79c43784015dch,0155c01dfb51e57b6h,0f589a48397f27d43h,05a7502d72921eab7h,01e002f1e10d22d33h
 dq 069bdc009247251b1h,0b6a7066acd36fa7eh,0645bf27c3b81ef31h,01cbd4e5ce28f6ab8h,0f80fb0d988fd3754h,0390c1267a4e361aah,04b03aa91d7cb6db5h,0e7dd54b7c8614ef2h
 dq 006bb676ea5a52848h,0bbbb78dc4af38c90h,0dbb9cade5f111b71h,0fb7548a03196c750h,008639aebb0cc0ffdh,01a65652ca1f7dbc9h,06ba11ded0ced46ddh,0f7fd0f8256da759dh
 dq 0c0536ba5ff5dae56h,0aed9fcc1c14e8b31h,0ed0412082b3cfa9dh,0649143c1e2ae3121h,09e7c5b0a98ccf152h,0dab21040c92f7bbdh,083168bd1ce3c9a55h,0d062f2b7d8e3ca5ah
 dq 030d2ede1196db5edh,08534324054520951h,01f85a67835b8d65dh,0746fe65488829630h,0b07d2907c9dda1dfh,0a7222aa6110fc03bh,00c07474fb45728abh,0348699183d8eda31h
 dq 081138a67d0ecd69bh,001f9e355f9ce3ed4h,060162d131aa86609h,0286cee4de469d687h,086023724e3bc8b47h,0aa5ab12cb8856782h,078ce8daf267c9356h,0042a4496e795503fh
 dq 099962913b7c08f1bh,0d06b5122fe8dba19h,07987c1318594d2a8h,0c9d0a5d8c7dce862h,07cf63c7e19a8b057h,0eac7834c2a9d5cd3h,016ec93d3217ad547h,0f864dee6cab5170ch
 dq 01fe84b6e5136d338h,05f4195b86231e675h,0e03ab96d0c859371h,0045df342ff9fca6eh,0e73aa6ad25d5413eh,026c44e07d5fb9ae7h,0fc112c397322f98eh,06372d7877888bb99h
 dq 0bfe1a542292cf720h,0db40bcf062c548f4h,04dc38ba3b12c2038h,0903ad7df831960bfh,0b6653695107b57f1h,089cb8a8afd33002dh,0b5188143ba324b8ah,09e1665d2931274e6h
 dq 0621e6e0cdbec500dh,0191e11a1f0a99b15h,0bd61fa7e540a0144h,03b1e9b0a8808f9dah,05b5823d132e08ad3h,0f6671997583cda24h,0f1fe4114af0a0ebeh,01fe80b3ac9f32eceh
 dq 04f92f6cd6665c727h,0feabb242791f00dbh,0248656cb22e04130h,09f48fd1ddffef9dfh,0e183d74f21f5f223h,0c61e544bfff7a5cdh,066c4b53f2342ff68h,0aeda7f3fee1446a6h
 dq 07365a605941a126eh,099f6d872549eab92h,0e3fa560f57a60683h,08a3c623ef86c205bh,06c717c27e25e7ab7h,04badc60e55b69cd3h,04297dc730f822402h,0118376bb9f320fb3h
 dq 054392cb4f185d9b7h,09d033d50a6c37ce1h,0e4345be6ef22da5eh,094b54fa52dbca14dh,043b23948607c5af1h,0f9dc6bb3688f8980h,00a6f5071d6462c51h,0f6b203e683243d1ah
 dq 0a77083439ea8a3cdh,0db6b4a5f7ee38449h,0c9be6f4cad0065c7h,04d2c33c1df9f2028h,0b58650cfffc01b77h,044f1be34c899f4a9h,005f1df1219c2a687h,0e685a300c57fc285h
 dq 0c01296eb7d83025ch,0a630d7fed5838757h,0d79cedb5f4c580ceh,0625650c3b3fdf07fh,03eb1b770e457ec81h,052b9f9f2fba5fe86h,0c83bc129f8a2ead1h,01c4bd59f58af4913h
 dq 0a0c3cdeea512735fh,02ddf74540bed396dh,0eb8d3d262403ad80h,07dcac6c56cedaa9eh,0a008ae6427e5f3a1h,0e7ef69086aace2b4h,0fb7e5e8f59accd67h,006d534020c28a037h
 dq 0a6db041c95791a04h,03b858949ebf00016h,0098e1204d94dfad1h,0e97f91852c5de93bh,09f108cf3c77e0332h,098d04fa6cf47da2fh,0b0f11e95d94147d2h,0e9592a3c61aa7e5eh
 dq 0aa6f387fb63f3722h,0531ab4a3e2ae8981h,0ec0db1a762bc00cdh,0d241c077aa317a63h,04aecb34c60dfacbeh,0913d6033223aafe1h,0f327cd50ea071b36h,0fbb5edd23f07a9d2h
 dq 082e55095059c38fah,04cfa2b729a7a4bb9h,05f221530811e162bh,00b88676114f79222h,0042e63a57c604726h,0286a59d698fc5f22h,0bdb2aa6ed67e79ech,04d28d29af8c65ef4h
 dq 071536bd43dd5d06fh,0232f9eaf8e665395h,0cd292455b4b4680ah,015cc3cec08582c40h,0833af1cee10723fbh,08f070048843a7a1dh,06d94838d4c17e938h,023ba1a631552e45ch
 dq 069c51849aac56b97h,039468153a8ee6866h,09894210be1e5d5deh,09bb0ade476708f88h,0c012c746cdff1d0dh,07dd1bc25fd0e32a7h,0d604aaeb4ca3bf85h,0a2d67c4ea5817f12h
 dq 0e78216adfb85c6e7h,035d12350aa8ef553h,001e070d8d3d12718h,02f07b743a42ac1a3h,01dfc17901984ab79h,06d6009f6b08b1cfdh,05e4078c640bfe92ch,06b6aed0ff6271b6dh
 dq 05031baf489031c0bh,0c3df2bb02a0b77a7h,0ad18a1b5c15fda15h,08d9d34a6a1c5cc41h,0a455f579279f4714h,0bcdb4c276de9854dh,0c47fc45699497794h,0acb7c3b83184829bh
 dq 0f67cd813ad05f26ah,009158d468b10feffh,0d2c411944747b302h,0f29447121ef47aa4h,06174e5fa2790f489h,0952609f3bb7b7419h,0c9bd78bf99cda00bh,01a8333e8ee493e78h
 dq 08c144d7135be5b74h,0afaee81888cb25d1h,0fd2467a0b12a57d6h,01402c2f8482666e8h,068f20e35cc389fddh,0e9058ffd50de89eah,07f7678208ad403f9h,086dd3dc2274cbe8ah
 dq 0571952fe2a2a3df6h,05d89a97dacc5b920h,07cc4c24bbedbb0abh,02a18798f3f24da9bh,0d8a05d7274a1ca3dh,0805e8698c008edc1h,0c5306968a5fe19adh,09c1ebbcea38a4fd9h
 dq 007ad52f21aa8c783h,0dd0de95193d0febfh,0a014cfc9f058c0fbh,039ebb39cf0bb43cfh,01f9e076d9cd5bf49h,0c5dff826e7fe1f74h,0cf417953ebda3d3dh,030577eeafb0067e8h
 dq 0b96f9beac407c731h,0efc874c5c14aaec5h,00e3f6d5f460d4112h,0ad768a3988d69b2eh,0a15f329a85bd6724h,064b42eaa6b9b2484h,0bc9ac51b068545bfh,09026f823f69abf75h
 dq 0f60e188df456673ah,001d828cfd95e15f4h,0c4df105d74386608h,0f4c74bbb4c07d7c6h,024e5e075a23b1499h,0d99f19ba04846132h,025898108e27d9349h,0834eb5fbc65aa699h
 dq 024e3aa727405aae2h,0af6a88d4fcc148cfh,07913785d8e99f49fh,03c2751be0780f69dh,0659b94529e2765d4h,0713e1da0c3f61101h,004f8e851275213bch,0ce0485fb04f9ecbeh
 dq 01ce937fd12df366bh,0d9ffd7495b747125h,00271e07beb5a58c3h,06da527be39c52d6ch,00eb3be07a3ef7fe9h,05a2aa1761ed240b7h,01f8f6f85355ee51ah,0b315d135d979231eh
 dq 0b9dad5e076a27966h,04c6c07060d07ddbbh,0efe214f70c5cf23fh,0e75c3634aa7e8be2h,09b59fff985c1bd99h,0fd6f9574aa196779h,0ca7b32120b4915e1h,064241dd6134fba17h
 dq 0331c6e0232e07e9eh,025cb60850c90628bh,03741d3d1f62c3d75h,0cbc12779d752a8c7h,091cb13f38649331dh,0143d1272d6b3c3dfh,0a5fec7eec382849eh,0f4a740f192f9e31fh
 dq 0bdeaa6889c9a1333h,064f6e803464d7082h,0041a41c61e4d0f1ah,0c4ee2eb0f4fb1012h,07ee510566b5fb7e4h,03df4a1ae7e97a59bh,0ae3dd06bfa4d5fa9h,0e530ae784a4c9a01h
 dq 0d21271e6bc338f27h,0a8c73b53f6e6153ch,050ae2fddc698f048h,0c29dd1f3ef3852f0h,04ff971882d586e6ah,0c1a53e4cd6d84ab1h,03e5572b5cabb8273h,071cb47189d66298ch
 dq 0457ffb1357647e9fh,0eb890d94e7e893afh,0dad2e266f8e30357h,086d17850de544428h,0e1dad8c9e39809e5h,045c829a2ed5c56d4h,0ce8ae5bb4c3040ceh,0c5feec35c524d85dh
 dq 0591d6de35d24de1dh,061aff16069f056eah,0e79a8993f661a04eh,0f5259d3de80d1d1ah,02da6598a05e176dfh,08d77fd1c489f9156h,0105d282b0819af4dh,05a4486e474f8cf6eh
 dq 0030b31385c280c0fh,05a7588793434fdd5h,063758c8471e56e56h,0eb02c4ae9c4b5a22h,0c03ee3796aef3ec2h,0ff09c115c3f4c0dah,09e9446c3b238900bh,040378e97350a66a4h
 dq 0da2a71cf03ee2940h,09d7d8247fadce802h,00a6150ca1e7054b6h,0502d592bb72b4c7fh,0030b043594e33965h,06090bd0639b0a72ah,072db85ec7119c6cbh,0b42a2aaa5e711958h
 dq 029821a97105df345h,0d68ef58d4d8aa1d1h,023df0ea3ef7ac887h,0df507ae48ac02740h,089d360aadd610209h,06aa1d83b9c3aa8f9h,09c5475a8973c010fh,09cbb01050418117ch
 dq 0c5953cfc9f74dfe8h,0b236c13e3ea5e109h,05028922c2eed47a6h,02e6e39cd1244eaddh,0bd334ef15604df54h,0fc45428b83ce76c5h,0b26adfa58d2c7c5fh,0091eba06d00459d7h
 dq 05f1341a7f378fad2h,0df471941193b55c1h,01970c6cf7a5a0a2eh,0eede70e14d7a0e3bh,04b498412b02fa0fbh,097a5e39878a58c49h,0e8d4d41acf3dafdeh,0af1cbed894f23939h
 dq 07aab42a6c335558dh,0baf6261d57286f47h,0427606e6beef26d6h,0a50611b730d2d4fch,09500f7b07a1ed37fh,0d6033f0664371d34h,010061e95eb9e11c4h,06a80dcac462e5256h
 dq 0025e68025ff00f35h,0704edfe6be4079ddh,0de4e77c1bf8a4577h,07ae3d06264bfc6feh,01dbab5312182dd20h,0ec78462622150542h,088667ddb6a8fd923h,0556fd2c273361ddeh
 dq 0b030dd7d8010c70ah,034117f8d9969d056h,07b518402d64accf4h,02f14f77525c16001h,0f08928787d88ccfeh,07d6671e7e54ea128h,07d185b3e2e6862a8h,0486a6798a3047fcah
 dq 03fa2e5c2eb7119d8h,0fbfb794225d6a560h,0ac5b8fa987e2d244h,05485880e263873b1h,00e4fbacad552e07ch,030550408bb852061h,03657e28cad33799eh,02f88efffab680b16h
 dq 09b994822dd2048ffh,0881c7988ef918142h,02b3020337bce65f7h,046b9b02f04b6c583h,0668245019e53d032h,0c027dbc88974f359h,076a63d3f8ab0291eh,00579cb56e602190bh
 dq 071572aa81612a7c5h,0c055489eb398f3edh,0fdf8221c1e32cb79h,04c451d38657ab95bh,074518e0846dee95fh,01d60c4c702a16919h,0d77232ccd5dea6a8h,0d556b41d87502f5bh
 dq 03b5a37eebbecdc4fh,0dd999850c93df6b0h,096dfad869b70f036h,097133e31b33df371h,036c2b3107a9bb3e8h,0dc7548cf58d7704ah,09f0989a1563c723dh,0cd7c5a741478be52h
 dq 081fe76767845f2edh,0c026e36942083b25h,00efd27819caf0073h,067bf12171b305873h,0046c83e3d3e096f4h,0e2487dead05d07b0h,0fe9f9a698eae2594h,0acc025ec66dc15d7h
 dq 0644dfe6c70276e4ch,00af24df08614c0f8h,0825d4db4461822e8h,0c1403558d87832a6h,054539d2112633a41h,092e14ce0b7000163h,03c6296f65a5b1796h,0cb0eda9b44d9948bh
 dq 0169107a197a48702h,0153c8a29cba755d5h,04d3e2b69c44a1644h,079714d030e8c0eech,06a24c368b286020eh,0f5c3ff2be1d7b9cah,0f980acd5ee2fab83h,0d2fefac01cfa13c8h
 dq 000c22e15dbe60199h,046cf69a6dfa0a60dh,086fe0342b029e1e6h,016a0d5391c3d5c0bh,0990492b3d04b4244h,0d1b417bba83350f6h,0814f55d5943c0614h,0c39a3f8b39626e4fh
 dq 080f830542b5a8243h,042c94738b709b74dh,0281523e02162663ch,02e4ad3d70c83193fh,01c486d6e3dda9037h,04c1b2b92962acec2h,022ef9c6258b5b28bh,022207b3a533afbf1h
 dq 0e6572341f1c16d00h,0dd16d597b1da85e1h,011abf722cf55369ch,032a85d63fe2f3980h,0c671d24f8d348312h,024a40f1cf7f24d1eh,041c54f3d3874ae87h,08b64ac0e7a34d39bh
 dq 0276ab38d3f355e55h,09eb978a56acf56a8h,012a598e0d9bb89deh,0e4809a9dcabbf198h,061e3a21505a364a4h,0d764c151ca3db275h,051605de2c2ba18d8h,0102007d85aec2667h
 dq 052df4133eb64135ch,007e5d8c8150b72b6h,0c692d7e3091c8166h,063c04eb3fd08e953h,00ce19abcd5cda647h,0c25250c1559ee140h,0e1967c1f0f509817h,06529a4466b836741h
 dq 0ca3ee99f141803e4h,0941f1db5dc7a722dh,0b7842e3d4c9385bbh,0fbcd932aee356ca4h,01c3a43845b67061eh,0294b5ced40cea796h,0e56d957d7f049ee0h,0f94288fc4cd20ba1h
 dq 059057a3f9f19a734h,08e6d4f9f07152a2ah,01d53cc25226e3e86h,0f33447f5c8144172h,0618bac6a99a72417h,0ca136b012f69b4bdh,024d16a558571dfcdh,0c841f434669dbefbh
 dq 0164373ecd7dac7bdh,0255a95aef9547829h,0754215ff6da483e4h,0653f6357c7dfb54fh,097720ec0134cfafch,0837e2645a4e528d4h,0b54ee39f0a4af771h,02ea64a4a0e169b83h
 dq 0733ce11ce72580d6h,0bbce179aaa381cc5h,09723138374b7f814h,0f6c726176cca7dc6h,0080322d367eb5892h,0bc3ea3c5b4cfb63eh,0b83f93ad1f6d9f23h,0ed89c1dae741a7e2h
 dq 0bd0def421fe4e9ffh,040df9595ca930f23h,0233533570979c3f7h,08f13d7411ecdd6a2h,0c171e9a92158938ch,00000e5fbc996f97ah,0893b959a1de26800h,0ac79b752ad7ab05dh
 dq 08401f99d09ca6f6bh,08b355d3d73ffd7abh,01789e6d73578577dh,0bca88e35be7f3cc0h,0af5678d135ac6453h,0999219103755be80h,080533293890a3a5fh,0d7a1e4131dff812fh
 dq 094e557ce74b9dc78h,054a4a20ad79b8037h,04fee05ada25c676ch,09e6e92a7eaa36072h,0c8dc7ad7719700d6h,0d3692638e6e5dde4h,08a9aae456a26bc87h,0be7fa0c1cf6f2798h
 dq 084b12ea29cda98bah,0c3090b51a4a4a2a2h,0d57f7d0c3d9d77b7h,06f4c4b501fe59642h,0068c6153ac41e406h,0c4ee6277af3b8271h,0163648ce5c28cd26h,0c09542aecfe604f5h
 dq 08bfbed59fd36517fh,0a3c20eb22bf170cah,0f4142b6e8298e3b0h,0881fac214dc85f2dh,0dde6670a9c117696h,08370dac5d3d13aach,0fb6a511f7336ef0ah,0ee3860645d77cd52h
 dq 07dcc673b22b872d9h,0ae9d2600e999c76ch,069a4d8e98388bebeh,094bab867f6b57a93h,0d931fd71a5d82ee3h,0d089fe6812f4e1e9h,08f6edde0ca09a3e6h,0d5c7d73e3e616d4ah
 dq 07b2f108ab801f165h,0b587d50d2a82a44eh,0b0bc95b80166d18fh,0bd83ea9f149eb78eh,05b8fc383b9093fach,02852c0f1197646a8h,0efe33f750b761e07h,02a3ca486fd729badh
 dq 0dfd63fa6cbd44b86h,0c05092d80134446ch,0d9be6f29218c2b8fh,0d51cb71f489348edh,03f6bbf7e3e100b59h,0b4e42a20801e56fch,034225ae38afc0860h,0dec4dc9ae9350bf4h
 dq 0d560a44fcff204ach,045c245d515a775a5h,08c52a0175218d223h,07b2d55911b1e59e5h,0705a0dc4060cd0cch,012bb680f95ddf4efh,0f5abbac987c49d7bh,0f71a96d46cf3825ah
 dq 0186876bab3bd1308h,0dcb75287b3b75748h,03b3a823e46612942h,0dbf203c3a61aaf44h,0ae8d0c7d478c2177h,0ad4be49534618c7fh,06390ce1ac56345d7h,07a76226843f60a20h
 dq 013f57ce9b7992ad0h,0be61939ca5b5a6b2h,0b317bb3394091896h,04bcb45e3591c6a0dh,093b67431c27800f2h,0a9ce873281f85b3bh,06a852891ec6fe961h,093c299dd8a9f01bbh
 dq 09f9223b41fd4ca10h,08c05de673bddbbd6h,06eb952100a3c829dh,003e8cb9306625381h,056b350452129b044h,05fd5dbbb0b485c5dh,06690a40307bb6274h,047a8733ced413d85h
 dq 0a3197b1375675d38h,0b2b898ecffe4fde5h,0b10616ec5b2a3c16h,03c2164b345374173h,021123c0415960e8eh,0b37d0aa459051b07h,0cf67224265cd40f4h,087369ce8b4d008e3h
 dq 0790a22d87c92b71ch,0b54069b75c1328b8h,034fb51cfc54bb9c7h,00b497c7e6439f4aah,09633a1f0db084db6h,09a1979f21af0a74ah,0f077fcc1cd8e152bh,0bdef059c3d2c7dd2h
 dq 0888375023aca01dah,0924daa77162eae58h,0fb12b112c25671b1h,00e3eca1deecffd52h,0e59dd9567979b952h,06d698d6c7c663d0eh,040c7de022ee9fb9bh,02bf931a526385c29h
 dq 032b3f6a858b32185h,01830b4bcdc8c9e26h,0ad090b0b8eed8004h,07f06cc2c5019967ch,0225fa9ad374d209ch,0c4faefe9033f546bh,0907dbd2f0e3e78fah,0cb063c46af6829d8h
 dq 053d3b37c20792dcah,0cb40787ca6c44bc6h,0dc9fbb2433659b8ah,02be93c55a9d3de7dh,0f65889f9037dd287h,05c0c9f87077049d6h,06397ab4194a1dd2fh,067305be3663ac009h
 dq 0f67c63b14e1bca56h,01bad878c33307483h,05718f3a186a8175bh,06662070b8d3e55abh,064f53e052b4607fbh,04faddb26c58a9c4fh,002d3f4e1d45f1e72h,004c759724c6d7559h
 dq 00e2d91513cd2b7a3h,0049e1185806088cfh,02fd747d94735b13dh,02c3ce1b6cc1b04afh,028a88d42d7ef7874h,04e9feb0ee0a79554h,099e70f6536094248h,00d4bd284d664622ch
 dq 0c982c40db3ead649h,0e4a3490031083377h,0ffdf1b3893f11d8eh,097438d233d930840h,07a55321c4ac23b2fh,03d5219e89ca37214h,038b0b286741903e2h,02049f80ff4a158aeh
 dq 014604e127f264b6fh,0ed976c012819b83ah,03b8ee1d7ac994f65h,0d874dd0755f83dbbh,04520c6247c9cb1c4h,091ea00f913fe63b0h,00485ba43ebd78b30h,0942b2f418ae19024h
 dq 0e1c734520b7759a5h,0110b766f231639e1h,06187aa6caf448590h,02bafaf08d882e66bh,0b8fb146da5d3a2f3h,002b780a10380a6eeh,0659cd655de260575h,04e434677a56771f2h
 dq 044d5a44d5becedf5h,01e43073eef885806h,0abb64f78c93ec77fh,0508980df0330c22ch,0a7a9d4641cd0eb27h,0586b02223170e556h,0e8a5d90d44d26a52h,0a2d29b502e7588b0h
 dq 0bd8134675ecfc9a2h,08f6962bf34adb3adh,0709b6a48a56f1832h,0fc3fd7b5765bbd8bh,0e3e7720cb874beb2h,0b5f0315a76690506h,042fb7359964cb7f6h,0e8eb2747c2cde90eh
 dq 0902e8aa9f1762ecdh,0a039df124ad257c8h,01fd55f7b52289e8ah,014013fc194fd0de6h,0fe61b1ef94e45288h,0b9209ff65b76054fh,08f53fdd2230c7e52h,0e36a2681d21a8916h
 dq 06420fb1f119a0db0h,01d903cd7a2fe0faah,0ad54305be2009230h,0d712ca9a8231fd52h,0e01141d997ba3fc5h,0f58f3a8fda42cf94h,04bd8598a09c98710h,04225fd0ed72effd6h
 dq 01b957902604b7489h,007d0beffba3351c7h,03064ba6bb1717cdch,0c82b0ed462513bech,0b608ef21ea4c845ch,0a70b092974244829h,0a25e8cbc78d71c32h,0e0665431e5b9f4d1h
 dq 07c414c10b40a1c43h,0d5029e0ceba9d1d9h,0eda164bb17449d36h,0dc089759e03b70fbh,0c9a20b6ac0b79fbeh,0f45c1815d36d7d93h,04b415b1e4e1ccba6h,0bb121eecf73e3ac6h
 dq 0789bbbbaffd88c78h,01fb10a621daece9ch,09a4e9e079f47b3c9h,045b3cfbf6c2d625bh,04a2097384bde24d5h,04110cbd0fe54a3b3h,01e88810696ae98a4h,04facd236f248e4d3h
 dq 0888ed8f60179afa5h,0085dd04b8ca67d5eh,0457ab0e1983291a6h,0d4baa73adba1ff0fh,0ec860fcf33e5136fh,02bc2d2dac643e4bdh,0da0aa32199179d6eh,06ca0111bfbc68a4eh
 dq 0a00b518e6e3fce9fh,0b2fe720ff51dc4cfh,0b8b52db6e44f5785h,03fba7981215587b3h,0f1f3ec94013a761bh,08405d5b2934d7911h,062409584cfc2cf27h,06c00f67a960c49b3h
 dq 0325db476e6349bdah,099e889ab84744936h,06a8a1ba1ba7669e7h,03636fa5fe6718e20h,08174bee6122305e2h,0db8f0fe85bc1a824h,0b73265c39c348881h,08d2e9cef8d86e1dah
 dq 028290a26d68b59e2h,095af704c16e0c1dfh,0402e30e12a48ff0bh,0ba516cf071d2afadh,045f8a4f7f566b53bh,0754202a4c2903fc9h,0d4831992d8ff7910h,0e29248123c050b1ch
 dq 0cd2f911a551b6034h,01587a825c321b060h,0467cda635297314eh,0c128be597a807709h,05d35919330c2ecb8h,0286b9e511e08d13dh,0bafbce76fd3590ebh,093ffc84b79fd6022h
 dq 0f3af6934a4614a71h,0dbacf7c15309ff85h,0f36820f57fe211c8h,05c8d9790a8696fd6h,0544c0bfe3cf301f7h,04033b999ab70f6e0h,068cc5ef8aec377ach,0f77b48e100f6b07fh
 dq 032c93bf940e4f727h,0a667a9da0212dd4ch,082de90250d28f061h,0b91c0ead9e399b84h,0e38752b5633225cdh,0b3025b4c9c5da062h,0e1f39d68cbdefe91h,0b5f96494b8847664h
 dq 029918123c5f9f254h,055b29570a531bbc7h,00cb86d3bb33989a8h,05f83be2e0942ddd8h,03c435badd314dc83h,0979cb922d99c1a1eh,0bd896a34f85d5c6bh,0995ca6bc2d91e65fh
 dq 01fcf824739d9b9dfh,0be9d1562888841c6h,052a61fe3c74eb0c2h,0c45239c234b5b17ah,034a3269c95e9dd4fh,02677951a539546e2h,051f517d94ecad047h,02df91ce2b0f27564h
 dq 014b0e7d7e780b982h,0d4c672cd4fa0468ch,008245c0df05671adh,087376d310501a5a1h,068a1667b8ed084f4h,06ef3808d32fbca03h,022d798e1f7c52d4bh,08f71e55f79133fb4h
 dq 08d16240f5d7ed118h,0a237f5ef28e7a602h,0de6b168a98269976h,0bc06016f361759c5h,066a1254a6baad447h,0eaaa34ed76b05edfh,08e6d2d3089293318h,092751cfc86ac84b8h
 dq 0c4206e5cba6e8769h,0ab81fb2c1cc574afh,0557d67a25690055bh,0de67b88d098597ebh,0ead910b8b0422749h,0d399b02eaf508ce0h,03d79929570285475h,0c9550aacaf12bf7ah
 dq 0e0f3809c2bdca68ch,0aef089a89b71aafbh,0705c1b704ac4dae3h,0b89247bb372f3a76h,070b2ec6fb92cd72bh,057af1304ccc27cfdh,00e9f1f2886d02f86h,0e5c51c913a05a810h
 dq 0fbb3b8a80da0ce0fh,09f665873ed36d9b5h,0ea9fcdb5a13834ach,01ee8e0fe8e20d5bdh,0db43aeb9c35205b3h,0d84599795712f63fh,0d3091c2ae25fd7c6h,0e6d15db5183b13fbh
 dq 087f2113a2f817059h,0fadaaef2749fec0bh,025d9c05e82f7cc0fh,0b786b8f66757419ah,0832288b6e2fc7c5eh,060d85af250782bb2h,0854c13cdfe679ad2h,056e6750f2b3d905ah
 dq 04f977ebca335cdb1h,0d44d653f88b0459ah,09a535075b43c75c4h,00000000069b57501h,001299bf10a558a88h,08f1e22130c7469ddh,06448c7c0ed8919d6h,0a86aba4c0d0eec20h
 dq 0f4c9424083e1f494h,073a1a32cb4bc0fa1h,04e7cd301d5f86bd3h,07455be1f0da7440eh,0b2ccd076dfa1eccbh,0831e6981b3764463h,0916076e3b25017a8h,0771ccecc8abfb4d0h
 dq 090d52033e4475f13h,063e5f71531682865h,0e50c0a9a7240dc5eh,07842148abbc73476h,05dc946f8665db9e5h,0979f06a216271ff9h,0ea319ac3c059524fh,05b529e65ccb96889h
 dq 0eb38d5cbffb7ff7fh,0b2727a1f14c35265h,0fc4fab582404c559h,08cb641659fb4310ah,093c90153fced5079h,04b56a8fe6267d366h,0e1ccc8b102e0b97ah,0e77cac4090a86aa9h
 dq 0b3ed936041219a75h,07d9a9fcf63ea964ch,08c2272afe234956dh,04bd4a0591d4edbc9h,06e05f0ce25cd47e3h,0bf7e01b35570e7e1h,0f09e566f5aefea2bh,0b2eaf377c4e5195eh
 dq 07f5d0e26f555972ch,083f411ea1430866eh,04712c1fedda48d1eh,055eaebbefc1af834h,08cf7c4fc23b6d6ffh,0f3260e390843978ah,0c502822ed68ca404h,005f5841ee3f190ceh
 dq 020e6a3744113d812h,0c4778de8e0983888h,03750b633f6539d29h,010f83ca2022df5eah,04717a5a7392bd6d1h,0f878fa248a18dcf1h,0ac161ddaaa27f59fh,0e86fa82a05e1ded6h
 dq 0aa044df81b9acc7dh,0aacdfa66226fc8b9h,00a18dc76cb8951eeh,079c8a004401b07a2h,066fdc1ed7a8730f8h,0bc24fb400897df4bh,042666fbff4663a8eh,0db1c00f4ff463642h
 dq 027580f89d647a1bdh,051e916a29a4f29feh,0d8d059d4874833f7h,03a74d77c184a7719h,0ddcfc34a54aecc5eh,08805184f75a65d51h,07017f09cc8bf2d46h,06b5924cfbb1a7218h
 dq 0feef19334aa2da10h,0101c6f556fac9ea6h,0b740570716a01b53h,0b2dc870c47acf798h,08a7ea259fde9b2a5h,0c429903b6b2245a0h,05abd8fcb947a9782h,0e63e7b4de70e9e01h
 dq 03c6f55451d6a83a9h,09682e2cae28c609eh,054c9299c610952aah,021facf8bc10cbc76h,0885b252edc092693h,0503efe487408ab5eh,085853c34f86f18d1h,003436bdea16a53bah
 dq 06e35bafaf1f9abddh,03d2f26d49829d4a7h,0f79ec253bfdc2aa6h,009d57502a7060fe0h,0fa694fe0049f9cd2h,0e3729a39714779b9h,0dab5c587be032957h,0f731cb0a6dd38f8eh
 dq 05fa08dedec72984ah,074b76b539ed4ba28h,021245108be73b779h,0c6a197fe88ebb632h,0071d0c6e2107aeabh,021a420137bc8f3a0h,0aa88b4d2433d94abh,08cb519bb79fe79dch
 dq 0beabb0c1501f3634h,076f4c18c08681157h,02de5c527dce74778h,0d69b30d5920fb375h,0452d70c44b509cadh,03b42ad26c60ad8d3h,09bac4a558b7e0c63h,0480294e6717dba5bh
 dq 003d5285df07f3cf0h,068eda2ff0bdd6d66h,0e9900fad8d3fd2feh,0e70cec217fe44769h,00944ffdb63896372h,0d7b83f17dc796718h,0f588d05be2910062h,0923e0e28b21bbf87h
 dq 06f98010a68476ea1h,040849fa947011433h,0ec7084a162b2a8f4h,04ece7202777b4281h,07ac6eb954eab9d60h,0e98125b643f28479h,0be461955ffa353dbh,008885f5dbc4a4102h
 dq 037783d755011beb1h,0af2356cda6a11753h,0f937cdd67ce8f882h,0c3744764e6158536h,080bd32160d4c4ba4h,0a6edb2cf8490e717h,027760a1ec2c01caeh,0151df25ce8e397f7h
 dq 01d3e27670883f693h,0a6a2283d3ea7ff14h,089abef40f3b30566h,058185f6a788f7b9dh,0cb3b1ffe0e0261a1h,03e82fdf30e528599h,055796d978a52666fh,09d7dc0a737a85cb3h
 dq 0fc49e0b74e55a5e0h,083eac682100a0be6h,0e5af61a2eabbf9f2h,06413cd3751d0c83dh,03241bae80133c2f4h,034800072f71b08ffh,0dc97dce95fe42429h,07f768eecaeb9bed1h
 dq 0358a7326f8ba5d7ah,0211fa3d474017d70h,06abfa7685319b9dch,0f2e8892f8666db93h,057ab5d4878332138h,0b22d2ca253449747h,0d88367dbbc98775bh,03bfffe84e2f52050h
 dq 0fb2ad8eca482aaech,0e325e22e6168bf54h,08192d0332ff581c0h,0cfe48b2a591f25fch,08a08f26e0ecae094h,0403c12a9a81ff599h,0b4ea0109961101deh,0a8e9b71193bf42a2h
 dq 01f332b6c65de5ae7h,021bb064097e082d9h,0e8a6ce3667196e83h,0886bfc1f4924f8e9h,049be8eedac51183ch,067c2dbd30907c754h,0e8df5bf4ce7de00dh,02466896db6f15b7ah
 dq 05faa0f29130ec9f5h,07f9779a374427072h,005e3a1b0eb1f0b52h,0b49d525126603c2ch,027e763de0add09ceh,0a110a5694b55a140h,0e12907bbc7fc7ff9h,0ab340c40902e3396h
 dq 06d2cc17971f42945h,0cef74cbd16d5c0bch,08299da83a4228eb1h,0dbdf6c3226862421h,00baef3528af46224h,08f46969814bb9829h,0938dd3e8256c0c0fh,052ac53fae12e0978h
 dq 0b2c22b9ba9187ccdh,06050d68304c96627h,04dd8d65d867099ebh,0a9ed220c0d72ba3fh,0a4cbeccdfd1ed2f6h,01e167c210c32dd73h,0c118055f708a3310h,06b7f36df062b8177h
 dq 05359b0acbe6d2415h,08a354afc2bc2a8f6h,0efd7480189d44a22h,0f7c6f1fb097b5f02h,07f2caae422d296a0h,0e097fafdbd232a91h,0de94206fec11173dh,09b5b0b32e1af3324h
 dq 0551dcab9b41a5298h,0211ad7af64cd5582h,0074ef1f4b2300c9dh,0afdec871db4378c2h,09e49a3dd23d662deh,0b334af520e13dd9ah,068cdf2567c9c212fh,022d81cf49e087f5fh
 dq 02cd42353abbfd3deh,07f4a50595e5e1e10h,0a16128892daa4730h,00b08f3682588ff8ah,0941e6f9e1a2d276ah,048b929ffc9e0ac2ah,0080650744fbc46b8h,0dca95cf37dfa2c9eh
 dq 074017c16d5d5ce88h,0102baf158cea855fh,0751c123940c2d6aah,018fd52cf750bb60ch,0e25d7493250bdc48h,086a20722a143e90eh,0fa736ca6cd8b5002h,00ab0c6489d378ef8h
 dq 054ddb49d0830e2efh,008546f898ddd5005h,0f130c89333b59ba3h,092ceabb784517657h,0ab6de50e32625ffch,0227d83e12f4643a2h,02c787574cca71495h,02ee94534daaa9cd1h
 dq 02bfa291f652d169ch,0e03a5dc083f890edh,0f0fd798bcdd44955h,06c09aed86291ea04h,0b3ceee9dc7fc653fh,0f7b84eb51c44a362h,0edb7b7b486ba7794h,0c9f174a6b60f0a12h
 dq 0917d362cd2e6ff2fh,00447429e312aabbah,0347b605c2aeabb51h,0dbfb74c77aa02c20h,0a6bd809adb5533f2h,05ab54d16b138b24eh,0340a766ec6277b65h,0703a2916e55938f3h
 dq 0a4e1c7b32167a3bfh,0062420bde692a3c0h,0fa97045cf902473eh,0b0887eafbec703bbh,0fa14bf689c008abdh,01088c9b5b3f8e4a9h,083f7975b392c658eh,016a6b6fdf326cb11h
 dq 05cf3da1456b459a8h,01aee075ee6e5ff91h,0a9f1b713e69cef3bh,06772283fa1f2deeeh,05777946bf0b85780h,0621b39dbadc159b7h,0b4a9e0df933fd324h,0a55572b429701a16h
 dq 01f4d7c5db069652ch,033cc347a9adb8872h,0ea00582331f7eb08h,0b1e9627986e61949h,0e129d724767206b3h,0d0ebc55f08eb3962h,015af1bf06cc42caah,01ea6f90e438bab24h
 dq 049baa4ca75ba2e0ch,0432ff1d2563e59e5h,00cc4712d58a5c0a2h,0d4e0c3cc67d0854bh,07e4ae8d1f5ecd44ah,073672a0389b91a51h,0ea1697f639aa28c8h,0652981c3003b90e9h
 dq 0b04c55749fa94921h,030345b4a628ab6c1h,0e5262c0d50e97e3fh,0f53a73cd8cf8559eh,05a04422494cebff7h,034a85d04a6fa69ebh,0dd1aab6f2fd625c4h,04d126c5ac6f6e0a2h
 dq 0178cad5fc2316256h,0917182ccd1ed7371h,09e4da159c8787af5h,0a35200063755ed69h,0febb1e8cfd5f776fh,08f56395b1f82f676h,0c8da175226ba4b1eh,00d02389288bf8484h
 dq 01c7b0f28859fbe76h,0503c2066b2ccc076h,0cbcf3a25136c9ddeh,0134593bb422c16c1h,0f8bc70c4cd03ada9h,07db677e10cb97b24h,017a4f992629212abh,0f6cd2053eebd4589h
 dq 09be439504c6d27b1h,023b2fa3400e75bfch,0ab10758e7a6afa53h,019101dd97ffe0279h,0856e62ea6bf5123ah,0a63832782eb2ae07h,02b57a7170934210ah,07ba5791b10a24d36h
 dq 0da3189d4152dc03ch,08cd391d9152f5b08h,04d45c1bbe542c11ah,0fd20b58e37353cabh,09376096335ff9e76h,0abe64cf53410fa78h,0bc52761a74add776h,01249e8518b648aa7h
 dq 0ee42609fd372827ch,0556e1aa6572feaf9h,0f9e43adad616de28h,09a4f1b25eccce368h,057c0ca055b21df11h,02a98183415184978h,058db6ba9e51d2506h,08bd102bd2a016c0dh
 dq 07bf937ab46822617h,011d239306e7fe932h,0bc09373721744c69h,0a4c8ec428dd5115ch,034080ef3301688c8h,0a36da687bc4cd752h,07bc5266f045a6ac9h,0eae67bfec1378047h
 dq 091396a0ec67eb73bh,0ee4b9417d68908d4h,0c59fcaae78307090h,09ab6428e97bae618h,0f7ebff199d7de8b9h,0223887d92400ea1ch,0e783b81b49ca799ah,0000000001a30a99ch
 dq 058ff2a3a41a3731ch,0c20472400fb90723h,0680a44198981054eh,03792ca4ec2fbf773h,064b55595f60869feh,011f75031cea9a376h,0822697d40547e5ceh,08ad2f7ecb82d1ecch
 dq 02ededd7f76ff8af9h,0794699ec8586ec6ch,0d83995743767c95fh,0264cda7e1fcf1065h,07427b01e908787fah,07487b2cf55c9ce6fh,0c69ac6d4e0d4dd0eh,00a7bca5298bc9556h
 dq 0d3c30d100f1226c0h,02d84ff8c2f6df11dh,0d53e57ea63a06764h,0f6c8157d8602ccc2h,06360f86e9b1c49c0h,0d64d3c30244109a3h,07d78a9c2463dad4dh,074243f2195fb59b0h
 dq 06e5c2c7b86a07672h,0ed98156007d2576eh,05f8168b44972844fh,07ebccfc7c1a6cbc2h,0274ae7950a124d37h,04093d61a4f26c78dh,0d8b525e756397899h,073bdc6a380484a03h
 dq 0c21227f5a344b91dh,036a9efd8758616ceh,01cb158d217458fa5h,099d2c79105a348d1h,0e402191aaf9f57fah,0feab9e471124194ah,0a4b8182b491ab1bch,0ff0e333a9df59faah
 dq 07f4577a4d366740ah,03642cdb806b29733h,0989a9cf6822f699ah,08f0a2a217fbde357h,0827d46fc28bb67e6h,0dca1c9a3491e86eeh,0d0e3447a8ab05895h,0d7db9c0d22eb5abch
 dq 04c5c72540ada1d43h,012a423037aba314dh,0de0de5bd465dfd79h,0a01930af6d6b89a3h,068ed65cf20b84a4ah,0a9cb826a82794d18h,0abff906e05d0fe2dh,0c7eeb3735fb0d470h
 dq 0706b8a460e9ae0c4h,0de395f377eadfeb6h,0b59bf238874832deh,02be7dc22f59770e9h,00096b9f5d5bfdaf9h,097bdaff41b0936bbh,0320bc9f4201f0614h,0b057fae5af5248ffh
 dq 0f71207f335de699ch,0ebd32aa27ab33850h,013143a31ccb32646h,00a9307f1a1624bcfh,0f171ac144e768774h,0486d005004e6d4dbh,0cdd07023b956dea7h,0e5e64910ba0a99e6h
 dq 04748eed7ead951d1h,092fe2ed5112bd004h,0504792b0629b862ah,078eee04529462505h,00f88824645a97f85h,087c230997081b51eh,05f8354db27c80413h,07524f3f2936fd1bdh
 dq 0de139c7fefdd4812h,0583750398ccd1033h,0c15599966a7a34dah,007275e0a14178613h,033cf3e405d34cc92h,068fcd9299e2acd83h,02bfc49f616f03293h,01f3b6ac272f2e861h
 dq 001f8fd920f3865ceh,0b1dc26f9db94f7ddh,0131d32a9c1f9f5b3h,020d43cdd9c2cc36dh,0981164b83a1b9e3dh,07c89f1435eb7c236h,0ec94dab6d2358366h,07b038af3a799d575h
 dq 08fcd0ccfa5768f62h,0b49bc6f8619051fdh,0d1422482d62da941h,02688d964abc4d4e1h,0ac10a2d493aee1d1h,0f57ca9f66fe20ca2h,023b18fdd9f21a31ch,0d9b59ef9d4c9b016h
 dq 0ede9b7eeb460117bh,0197452aab0e52325h,0495ec8dce1f6eef9h,09742f4bf0c1301a6h,0c9e6782ce6e257e2h,05b49845d3c5f4a81h,02e5f11dc8470c23bh,08efdab713b94830ah
 dq 099d51dd26c406e0bh,054a5cb69df3ba5e6h,0613576aae448b050h,0be5896fbdcd63a7ah,032b707095c88480ch,0825479c418ab08f1h,0e2afe5ac619a7e05h,076524303f252e212h
 dq 0b3b9764d5de42cd1h,0f765e1b3a3e5ea3bh,0413f6c74b463dbddh,0a30109096d9f64feh,002e7e7d710c6039fh,0a95c71fea54cdfb4h,084e4ad7d5f8cc1d4h,0f77d2b3877042a68h
 dq 0a89a88b610643e0fh,09acbb5784f3fbfcfh,061ba6fe22fde1650h,0ab80cd8ca4fa6923h,0da4b2cef11f7249bh,03b65b182925b2020h,03dbe5153370a0b4fh,085f860f415576689h
 dq 0ffeaafd48a148e4bh,0b55d76989252702eh,0f97f043bbaa05423h,0eb9365611ea55463h,09a788b84564703d4h,080393f755ad50731h,0b41c0697d9237366h,055c594b8d592f0c2h
 dq 020942fe0aebf5057h,05211309fafd66436h,040fa2722e4ebe2b8h,037f6abf0fe9dbdb6h,0f7defcdb8315f19bh,04ea1dd9486998bbah,03efaaf1b6c3a6d8dh,02819793b367a4916h
 dq 0a16eee3b231a2946h,088cf8b0ed9de3dfeh,038cf3422c81960deh,06d389c8119e074c6h,0648717027aca4369h,02a85ea78d151e4f7h,044dc89a8d30ccce9h,044cfd0d48957d79eh
 dq 03bd4ec20b6e0016ch,0318e5d8b9577e880h,0a97346e3c0c76d56h,0a9071a496fbdf43ah,080bebd1562107e7bh,0e7f23633d8e68efdh,00facd04dc413a0e5h,0f9b2cc7712eac0dah
 dq 0070eb36019b9c769h,0af18ace6fe3e8146h,059d395e2a2799c0dh,0cf7710b15fe4a649h,0e85461a2d2d86085h,0c6b8da25d6302f18h,08e49565f3983812bh,0be68e5125ee98ab5h
 dq 093b487f576e3e43dh,0146110e23711ea17h,02d024db771d3df3dh,0f7a3ffdfb76fd886h,0f229c91c4d78b90bh,0d2fbbb573fea70bah,0974b43d990db1161h,08fd145319075d026h
 dq 006bf537de70d5ed1h,0beb2d2eec8a5c571h,0932ecb36ae514228h,09cbfeef7b9a15faeh,0fcd7999d95936475h,0cb7cf22fb6f4a5b7h,065955a19d2c5cb1ch,06b67152e924e4965h
 dq 0809b827ee84f232ch,0ba8ff60fd6429341h,0dd46330749cc9c46h,0b3f6616e768c97f3h,01dcb902f61458746h,0dc135c7029f6ce05h,00edd334146dd7abbh,0fec88b6d1cde474fh
 dq 0e758ad49670caf3eh,0b8b56c3c04ba5f95h,09aa6f98b02e79e84h,06f82f5057ec4afe1h,012fbc44e513dd2fbh,0b8aae477881e6d07h,0cd6f76c96addc757h,05933fa1aeb67a1f5h
 dq 0b8c048b141eaebd9h,07d3b25762c334548h,0a7a505d1491e1f6bh,09eadf25b0aa929ach,01a63907626caa86bh,07a8c2a8f4166cd10h,0f449a0fefbf04729h,022f421c03da6d992h
 dq 0c0235a1946b73b24h,038ee5584f238f9d4h,0a839e93523b89756h,00ecdfcd2f9160771h,08fe4dc74c5c624b8h,0eee10fe296827122h,0e0b235ef8cb8b659h,09612a309ebc8899ch
 dq 0d0f8e1097280d07ah,01bd35cd8145f492eh,0ca4581d571a2e25dh,07bcdacf5fc9525c4h,022cdbae48991f88eh,057453f7df3f69b24h,0e84e510be819258eh,002bbbca632f77e15h
 dq 0536319f467e874b1h,07ba7d199950a8c80h,03537c1caefe0f4bbh,0139520e52e0cac4fh,0559650ed7b37fcbfh,0a6e93856ac612161h,05310090c0e9f021fh,098a32be170b4650bh
 dq 05d888bb689e3ca71h,080a92256a5ed032eh,010a00432d8913fa9h,0627387315e60e13ah,048784d2b21f34903h,07b512510d0675e20h,05749e56e851cc381h,0ef03431de0d6e2c7h
 dq 075d6e88f87344f3ah,07e7d4aa291e52f63h,094938f29d5137da3h,0f2045950b5a6795eh,073652dfbfeca9bafh,0bf80e4fe59b58b5dh,074212bc722692b5bh,0dffbf4a3082ae459h
 dq 06327a9822b2c8269h,0a24610c6a2c8153bh,0ccc0c8fd452c4261h,08092759c6e5aa128h,0f06b757ab60c9091h,0ffefc1e0dca77632h,08cdf2eb35d28f48eh,06d15dd0f22caf7deh
 dq 076854c2d2e1d39a1h,00fee050cf0635d80h,04cfa1c89296c3d93h,0428e38992126ee09h,0d667aa8b21c44618h,0232ec040d878a2afh,086766b39db27df78h,07dc2295132bba800h
 dq 090d00c2cabc7d9b0h,023e702788438e86bh,0bb47aed57be555e3h,0c57708d2f207dce1h,069f110a91267c866h,0bc32587b27093b39h,07dfbc6379b73a72ch,00413716357a2d91ah
 dq 0d8336a6e953b1e3ch,0344d243428511918h,0bb055f94b07f898ch,00a581a0d80dc0f43h,0ee975fe7272b27b3h,0cf35b86e0c501276h,0976078dc749d1db0h,0d2724bda50cc39a4h
 dq 016909e1a545ddbf1h,07da47d019c68c6f9h,05a52c712d09271eah,0f66d7223d6c22b47h,0a2e806ac2e9cd8fdh,08bc57d4e9f6197cah,0f5bb06084b19a8bdh,029b0365e6a442415h
 dq 0f81ca611384bd1a2h,0c53e136e73f73282h,018751e7fe7c23443h,0137f74f584c1e0efh,037226d9116f657dch,08f9ef4945f45bcc5h,070c00ecfeb990dc4h,05fbb1696bd7075ach
 dq 0c53037072576b334h,079ad34eef16b1deah,0acc1aeca6bc6e32ch,04afb9fbba82c2171h,07cb35ec624124610h,09bc9bf201372c3a3h,017ecfc8151b042e8h,01b428ef8bbe37ad1h
 dq 0d386c609c0c81675h,0825ce87636540e4ch,0629334bf643e3d69h,01afa5d6033d68805h,0bfe260ade4d98113h,0df4bb603f2cd599fh,03deb82d1eee1ac45h,0c8e191f137e915c7h
 dq 05be139851e427941h,0452a646aa62cbf2eh,0c2494dc8d4b62671h,0a1b9eef3ac92cbdah,078edd8c5007dda6eh,09c54dbce361731f3h,01a829899c189dc78h,099a9456511cdb15ch
 dq 0f349e0705f24a62ch,0e3a62c65c50e8e10h,07be8e0043fd1c354h,0e8193bbd374837b6h,0c58c6998d7031d41h,0c7a0e48b5e000000h,012d0f350e1066f4bh,076a12cf4230b0b66h
 dq 06c8273c24d23fee3h,0f4c803ce70b70685h,0580f628548e43e76h,0ae7a613351e6372dh,0981990bbe6216a42h,0d05925e674b9f99bh,0b4771a788b9da4d1h,0bf3a0b1bb9a9811ah
 dq 0bb36ee55c26acc1ch,02d503f4b364ffa99h,0b8ae9d522aa75376h,00bf379707c90d02fh,0483261f2925c900dh,0f42bed43cd49019dh,0fb725a29c8dd500dh,00f112fc7c7a4bd3ah
 dq 0ca7ce52a781ebf6ah,0cc153d44ba13808fh,03101e8854292b13fh,0196ca1927cba032ah,0a258297b01ef9d41h,01aadda3cf8274efeh,06d7eab379d72fb70h,02c2caad45b0cde09h
 dq 025148f24792749bfh,0cdd8011c203606c9h,0cf4f7bac1aa2ebb0h,029aded1051cb4fe2h,0f3aeb7a9e460474ah,02285275c98f05f43h,097ed9711c81b7030h,0fed53ab2e0dfff62h
 dq 0134c3aef938916a8h,00d4c5e46036ce3a8h,047d951ada950edc8h,044c07900755ab225h,045bc8736aa32cad9h,0a1edf124858c3390h,0a5271b01f560a6afh,07f9e1e8fb631c60dh
 dq 0ee21574b6ab8a761h,0f66a663a07d04f51h,0e49dc4e1b394eba1h,020f982e2fc40e196h,0b8ca5af06052fbefh,070ff44f17f9f03c5h,09a1bf1b524f78f91h,04d1e9a345b65aa87h
 dq 02d76667d491cbb1fh,0af68907333369c13h,07404b014d781c526h,0836cc1e10a4eca0fh,03fd10215a9dc444fh,08389e59b3bb44de3h,0393ffe9dba0d125eh,04cb4425d21bee37bh
 dq 0b4c8d4d66837af94h,0627345b4be281401h,02a5b43ac712633d5h,09f0491554bef3bf4h,0cdd638c02f392f66h,09b5fcb303af95d8dh,06aa1c9cee03a4eeah,05684481eb58cda7ah
 dq 0073e3a9191d04e9eh,04e2b1a625e978db9h,01c068897d1b94c62h,01e3163776d212be4h,07494fcdd51c70ca7h,0f5229fc4113aeacbh,0c3e282c8d900bd2fh,0e20ac6f44e7cbfa6h
 dq 0d0a74fc58d87e7c6h,033a3d84f2cfaf736h,0b7ab2009c439f6c6h,0f9ce0330faf74bf1h,005e2168c8c14ed5ch,0cf0246899d357820h,068f569aa11f285e0h,045e174a73c638a9dh
 dq 00c753ba7f7fff3eeh,0f449a89470120966h,03f290d6955033fedh,095314f6d6f364896h,0542b4885d94d1f11h,04dd43d409225c412h,015f341fd9dd1795eh,07ef1cb230abe34b6h
 dq 0740ec8bf49f2d927h,05bf1ac242ae8cde1h,08e409aac8b240d60h,0ccf05e6184139bbdh,0af6d7f803c558eddh,04e84816d172447deh,0334534581335087ah,0dba682b8f8be50beh
 dq 089c127268fa9f58ch,0902530807cfb2251h,0c891f5fed21cb7dfh,0d247585cf757076eh,0037b97df6e0f39cch,0ee8a9443ec7d78c1h,047cf1c946815561eh,0b865196a7e1da527h
 dq 00077f863f032033ch,0fe309f2368dd0f35h,04dbbbcba5a5776f6h,013fd62bd5c28f90dh,075f614aa8a087e06h,058fcbf8f5dcd6c25h,093e285798f50ad98h,03985dd97484c8055h
 dq 07fb21786447b7112h,035359f1596bfa1dfh,0cb6bd5707ae42204h,0401cc453110bb3d0h,04e3c5526b39a3dd6h,04d875aa1d8d49fdbh,0d5b0e44bebd77157h,0e5b8a4a54fb3f574h
 dq 0f487e31aa35058d2h,081303495c9b795d9h,01dd346ae1d6af693h,0f138372ec8f0c37dh,08b7e6517b87a12d2h,03f3ae7f4bf5e05c1h,0e5a7483322a05355h,02cc383116ca8bd60h
 dq 08be0a670dc818cb2h,0af2c5f695e511960h,040687cfba834a8abh,0b902735ec01293cch,00556b0e736e84011h,0ea072f847a7555f6h,07a7320cadba66dafh,0f08ea1bc3c80fb86h
 dq 0243352fb47b8a266h,0dc604bea44a1cf82h,015681f9388eeb880h,0543ba5296dcbccb3h,09ff19908b41d5b03h,038dd85ac12b8df97h,0dee9d7137c4ccee8h,0d75923af00b260b6h
 dq 0e019fcc7a6e2ec5ah,040b5353514669d7bh,0daebf00406f7d6beh,083312f116efdbfc3h,057179cd9f98b6e9ah,0154f6009c60bbc04h,0fd81adf80a810762h,032688002bba1f28eh
 dq 0f70596d1ca9d8484h,04b6f2a1cec5aa7ebh,0934881667c4ee57ah,093465e0c5bb7b2e6h,0c6b68b98a4a65893h,040f2a0153699e0a8h,018d131da47d53f22h,0909c6ca4b2cf3764h
 dq 07b46ae224bf0d182h,01c5b672f42f086f2h,0ee3c17565f37e1b8h,098a12bf399c100a5h,039d2659c1df10171h,0ce1c705a7f182bc3h,081536080b19d3106h,0cb3277982a17c465h
 dq 00ef8cf9275fb14cbh,099e8eddf07a5ed44h,0e046c93d5b975eefh,0afc4c4c2969bf77fh,0b3e66643ab347d89h,06863f1d913cf22cbh,027337605d52356b0h,0178732b5434527a0h
 dq 00fb5b82defe6b9b3h,078670a9c40949f34h,0d04987c0a3e5ce76h,039d23ae299dbc0e6h,00a5f641210a79975h,08c3d378ca4806f84h,03155b8c22130abfah,0dc67ba1c5ee99e63h
 dq 034b72c10e96005e2h,0acc7b4f358354c72h,08b75932f836dce9ch,0c87257930652b5a1h,09ee96780b72a2630h,096b7f5c796fc492ah,0f5a00dee3507d72ch,0ed66ac2185c21cb1h
 dq 0d465fcfecf8d207dh,0af1a4edd6cc3a69ch,0fbbc1e45d42829bbh,0ccf8f3e7c49bb7bdh,05a48a2b0f426a4d8h,08525c2ec8f3975a7h,059f17efa5e1a4727h,0c2dc52ff4f03fbc3h
 dq 05774913edf5ac916h,05f63caa727f0669ah,0dd375767c269f208h,010a366954757fecbh,0cf111d8072abe378h,07d125371eaec1f1dh,0bb7879e76caba9a0h,0464701c55fd902b5h
 dq 033e2695c2b1b3753h,0c8ad447211bcf68eh,0a9d796acb884b04ch,0ebb40aed2afb859fh,068089520d501431dh,0dbc5868d1cb7e817h,013238f59ad98dbf2h,0b7bcaadeb16f0a56h
 dq 092587149850ed828h,0c623b9f4e3e884f0h,0ab3192cd250b831ch,0b043fd164f0dd52ah,00a0bbbb11428bf79h,03ea1145d70348e76h,028e5eaf0ec27ca52h,0728c95f38f0cccdbh
 dq 05122a1a199442c4dh,000be29766f8ae1e4h,0c235475f3dff06c6h,0fd3e6c7f0ade38deh,06c5fe4490265cf89h,022084f9872860f6ah,099f2c0443a9b75e2h,02572448d1052baedh
 dq 0a8ca1b848376c9c0h,068e59b7f910606a4h,09d7f36aab90a077ch,0b34141483eb5ab87h,0ab0b620e514ef0e5h,0b81a456f8b2899d5h,06ef4fd59a95f8dc0h,0f3bad982598e9005h
 dq 0d18618b3c986f628h,01f598c2b80e433dch,0d3b4dfee31879210h,0ebc7ffbd6ef8d702h,083794ff238594d42h,06c731da2b315fa90h,067053381e3f974c4h,0964a79b2c56af3f0h
 dq 0b7829708ed3d4adfh,0393c519e007bbeb8h,0346be76ada4d0140h,05f4b27c8b1447fe0h,0cce5ab24e77b3595h,0d2bebc5a747b17f5h,01f511decfb88ad67h,0d6c265e0cac91a00h
 dq 0cd8d37a113b809d3h,0cf3cb4c316e1ca7eh,0f69bfd270c52bca8h,050340c4f6dcb86a3h,028c55628fe2af4c6h,00c36576b01e7ac86h,0f9a84d119824af76h,093fb2c751e9eb1f6h
 dq 0550beeb12aae4a3fh,0ba0a924266299847h,0cfc135431923ba4ah,05d24bdbb75c66626h,01d3ca183b4d7171bh,094f2d9173ce71ad0h,0104a7abf03f57942h,048c56477f36a2601h
 dq 04ed3d74a80b1895fh,048798ba3005d25d1h,0dfe2b82c79c678d3h,05fc348054aa6ae2eh,0b8b14233919d2ed9h,0a8431a5f4aa3dd0eh,0746092e4b8238cf5h,0fa8d16d0f9ad3a60h
 dq 0b538ea3e9ef94554h,07a32f2966dea7385h,090302f2596f1e1aah,07c50361f43273d24h,0df017f2d8c26568dh,062595a1ea46cbcbah,06dc8df4f0f7c5348h,0ff7661426b65def0h
 dq 0cc7835df64faa2d9h,0510e7d19439af5b9h,08ef4d4547a0f698ch,082e95eaec2e075a4h,0a3572138784561f7h,098699d5c39a0e16dh,00c8b667e3f9e7b92h,0e9208af469740a7ch
 dq 0908685ec87c2a119h,0d0e51be725746ba7h,050d7b5cc92ed7544h,0eedcb1704d20b750h,0abb8bf1205b09cdah,072af7089e36f5853h,076dd3674eb1cb7f7h,0dc39e1d8bcd9ed34h
 dq 0fe2674a1388528cah,0141bdcf3325fee16h,0e6004423ad4cf35fh,076c6edd751d6b135h,0ad3f70cf79e796b7h,0ae131e15f0a53ea2h,09458eb5e479bd842h,0c15f98ea24290d78h
 dq 0e225029ce3447607h,0a12058b5a6d33fc7h,06670afe1b4952c5dh,0ebfd1161e01b7c6ah,01c3c4ca6428dae9dh,0f7a7b4ed0c3ad0ffh,0bdb0303aa17402dah,02753aac06ed0ae36h
 dq 0b88041423754d9a8h,01bbc09fe02a137b1h,0688bc3b38a23009fh,00000868a3e267f06h,04e402c57ec410200h,0e409efbed4840f9ch,087264ea66b9ff0e3h,03198ccd3806752c3h
 dq 0ec0b2140e7f4f610h,03a8680553419d199h,0b7879abf876e46edh,06417413a55b12517h,08d739a21c9b12ac3h,0309625e79f45b4e6h,07a96901bd4a9fb4dh,0bb1738b416a8bc76h
 dq 06b59d0e187f0d558h,05b6764441fdb9d53h,0ff85f96261c7fe5eh,0a44d27c1d980fb65h,0b05464e8efe7fa0eh,040926511140c1cd6h,0d1c05823f4c514c7h,0dd7913a79f019061h
 dq 0f12fc15f8d89eaefh,0cb0ef6515a15cca5h,0a49f2b16ec4ff5b9h,0e4ddb6e202bee544h,0a7192ae0c4eee16ah,0563bce0c23d45d49h,066f90cb232eef72bh,03771008aac938b8ah
 dq 03d06db925944eaefh,07d195044085aee2bh,0d2944afdaa5853eeh,09ec8e0a5d4f25211h,0c91a67a0d6cbada6h,096b373f730ee7454h,0073e15835701fc09h,02281570f76310a56h
 dq 0248065deec107b96h,03639d9b679060ef7h,07ff931ffb77b1583h,06a75775c00c76c1bh,02f438be1b70fb4d1h,0682d2c545fafc7a2h,09080242496d58048h,09b6838fc88f34683h
 dq 0ad202b68ebfef49ch,0e19fc62577b6de1eh,020314b16dccbb52bh,0a5f6cfce1d4ca8d3h,0c86ad4e45ad28ef6h,08f1d5994d4e0f334h,0d98a7c10ca082911h,0c8260d5bec875bd6h
 dq 04b61957cce1c72edh,0e5cebbced3e77da7h,0bcb17ef36665ce08h,0fa2b689c5cf27dech,0154622bb717ada0dh,0cab02a4ddff566b3h,017c965ca4c0e3b22h,0ae579b4c33241bc8h
 dq 01bad5a0ae6217730h,00dc73ad86aed3dbch,0bcc4e22da7e3361dh,020d2cb1ce901acf2h,09f34cab63959cffdh,06902e8db7ee75c98h,08226b2c4f3041adch,0a213574b45a19e82h
 dq 06b29a904f1c7788dh,079bf4af11b962b6eh,04105ec6ab3bdaf38h,05b10b45fb07667dbh,09b75e99d418e8a6dh,0b52cc16dca8f9d92h,06c450a8367f18041h,024a02a1a9e35422ch
 dq 0401dae1fb3b09de4h,0f3d60211ce3fdb60h,0f13a10357aafbe7bh,08aafe091acb21883h,080d7f939cdb0f9e7h,02f1e7e68136d461eh,0b500f51e0535e84ah,039d94f6c6d5bda10h
 dq 0b4890add6f44dcd9h,03cc041ef0c3e674ch,01bf578044835d77fh,0b9df9757660bcdafh,0a6ae9d0dfc4cef3ah,0720f528b1dc27c2fh,0270923669dea9b19h,0ee8fbd19855aaa00h
 dq 0d33fe9d184c67631h,0fcb85779bc60d4c9h,0bdb4ce2e22fe0b7dh,0edf2e4d7ed2389f5h,095c47e86bf65dd4eh,0f99aa30ddf973c91h,0b012d36a66ca19d5h,02bc58220be4783d3h
 dq 022c358535d15113ah,09b97f68635f6f651h,0985056929fa89315h,07d92a522c36d79dfh,03ab7ba4ed2d7776ch,0edc29957fc9efb42h,0f3300e4a8ded7851h,00267bda71bedc040h
 dq 0250cee3f827cfe94h,0919194506431195ah,05ef4449f468f37e9h,02d76b630930bdd05h,0c842d90bac18d482h,05ce9c181ffdac463h,0ff3b771c4735665fh,0fc9837da7dfc1a10h
 dq 0504ed0943f1f1867h,0a3ec237f4e92e1f7h,01a0e6d0be1f8e520h,0677f4fc22db73a38h,082c70160bdce6c80h,00b04d7686dde0f0ch,01fde9f58c88a10ech,071eac2b40abdb78eh
 dq 062028a9e510904f4h,04089c2701834a236h,0f6b8e83ed7832310h,0c6edc6ef8e049b70h,004a90def5a81b4b9h,06cb9bd0fe8cb4612h,003e0b8b2cffeadf2h,040a382ead96dbf0bh
 dq 01208c0f67ef537bch,09f0bc3ca38ad0b55h,02dcb094cb8180ea6h,0a1c02028ae5ebba6h,07a55ddae5482a482h,0107f3d3541986cfch,0d7f655fc8164eecbh,0eaeb0269301e6cd8h
 dq 08971df62f4adcd26h,072b33b67ace29299h,00b0d4fdd582c827dh,061f3a0a1d3c9f5c3h,0f0dddca4e18c6bb1h,01efbeff51258bd4dh,0197743b9177d6e76h,0327a1f81fe7a7ea7h
 dq 0423539041dd058aeh,0ddf87adf286fec6ch,0cbe4e9a518d47adeh,087f6b6265d161602h,045b49e6b0bca5fe2h,0737e7c9916f522c3h,09fafce3b2c5f6adbh,0b489826bb6853e54h
 dq 02fb2195acc3c1a91h,00c3514fef4feac7dh,058b764e3a085316fh,0bab5731b96759032h,02a25b6bb03a73238h,03f20b8c36007e4fdh,0d794180e89e65644h,066d70537edca41edh
 dq 0b7e05d35ff8cb428h,0150efe57a9367f6eh,06cc1cd6f0494e3d5h,04127c86fd688b9e1h,00647d7a88319462ch,0ac3e88588a3b29e4h,0c41b25cd356dc910h,040fe260d2ec7c55ah
 dq 0cb517bfed68efcach,029dc8c5555b0b79fh,0ade773e036fa5bach,03b36cd59a3a41f2eh,0cf2abd57e8c94203h,0247c38fd82bff027h,0dd058a569374e039h,0399b945ee9c1fb37h
 dq 0253e20b59387681ah,0099be8330e2a98c2h,058c5e49eb98a4741h,053c61bd22bd2eebch,00d2283ce402e7081h,0a73dad5d5cf51039h,0c20577a41606b4bfh,012393556fc9c781ch
 dq 0f4e64d5f7116a37ah,0750ddb0c22808242h,0babc18f306894203h,0dd19727e199495e4h,0ede7e9c509f93d3eh,0ee3d10a6f15113f8h,0a3515d7a6aab6857h,0c7256cc735bad419h
 dq 0cf3a8fd8f67e3f00h,0b8179df208d02cd8h,02b39f5b4b1f50053h,0d58caf8b722ca8c5h,086bb48bd5ae67036h,0d81b647d80b7b37ch,0d67590690c91605dh,0aaa0d20cd20b1e95h
 dq 0c44eb2f3e5bb5142h,0d6c48a0d8a087105h,078a814972011567dh,0a33fd42194968aaeh,07398334df40c1b04h,072ec26c8b8602d1fh,07c6b2185c29465b5h,0f51adc1abece61f4h
 dq 07a3b14b6631f1db6h,0f9b644098c6257d8h,00194a83088957e5fh,02a01bc674659ad95h,05fc26bb36d2eab63h,0fe94e9816e64934fh,078011751609a1d47h,01ecd347724bca863h
 dq 002dc7165ea438ec0h,0bad1e84c0325ab2ah,08460597b9b8762c3h,037ac2203b1dbca49h,03717696635ec2832h,015db87da75431253h,04cf744a4756e5ad3h,038184153e194e98ch
 dq 005b18c591c678371h,04b609d5b09e3cee8h,0c2991dabcc8e37a2h,0a7831e5dd552f71ch,0594058c9bdc4a124h,05f8f4cb9e1c4a304h,0fa740a2080e784adh,0712213ab0b4307aah
 dq 03d9e810e54b501cdh,0b41d615a4b67b7f7h,05accfebbdfecc02ah,0c4acee20db14feb3h,030691b304243f041h,03560c9746b283345h,053542fec512656ceh,0dcd5cc65a3efdf25h
 dq 003517ff4ee40b7b4h,03e215996501193e4h,05e9632a15c55c39ah,041fb3ae00a20ad14h,03b39b59e7f8ae7e3h,0929e3a27b3dcad32h,0b199db83eebdc278h,040350c4ea566abe3h
 dq 0bc0f282e8d3e7273h,04d8cf46948c0ae62h,04f2f8afd824abcc3h,04028f26841a39447h,00ebbd05eceff9c1dh,01affb39f176f5b25h,00c2b0ed5ede5f089h,0679a79f7f54dd336h
 dq 027997d8d2942121ah,0d4d6faf059f33565h,07fdca8f6829f05c7h,0a3b0c9020589be85h,0f96ec14d7bc7b839h,0f912763eedda19cdh,083a7d531f6bbc64ah,0304be3b5a42681a6h
 dq 05ea7ef3775ddfbc7h,0d90c9620003b7a50h,0f9573b14d0b9d474h,01edb647cbac27909h,037c9ceed314dbec8h,05afaca87f20c8964h,0f4480ffb1da961cdh,088219764ece678bbh
 dq 0f9c414cbc1ee23adh,037c18373cb0f865dh,0da02d1c247b60ad1h,01f3175e23b1d6556h,04d7ac7b792964470h,0123abb0d5764f23ah,0af306b8a156d5b99h,0d51e24f034a2ccebh
 dq 0c34cd8d1f017e3c0h,0e1acb41d1cdfbc58h,0a2b442d153241f48h,0d8e53f984ba5dfebh,023f4385f3f0b218ch,0b608211df1dcde9fh,00058686e19052102h,086dfd60439e41f75h
 dq 006290906ad222d16h,04f13c06e1ac56c4eh,02babce3dd6a04014h,00c260c36b2ae398dh,0c8b296af7f3c6322h,0c23afa7b0ea02bebh,0451df9d01292f23dh,0474b31145d8a5349h
 dq 0260f3ccc6c3a45b1h,0f8d3a7bb5fe428c5h,07aba6fb1b751c949h,096f81569cbb94624h,014c56910a395af04h,0ced0742a1058e182h,0190df722aebe7371h,0c760f507226b37bfh
 dq 0421a3f5195ee0ddfh,0c746087977cd0299h,026b19f476ca6aa6eh,03b0ce78499077ad6h,0f824be6d0d000000h,0140e18f098f4cf21h,01c48ad3a97ad81e0h,039505b1492053c9eh
 dq 0ab40a93623c047cdh,0e9c7c21c95072e78h,018e047145df8c58bh,0593d37c7329ad109h,0994bcca60fc5a27fh,0dd3272be8a260651h,0aff915f44628d648h,0877b6e8da0696a6dh
 dq 013dfc1fbde44cfdeh,0c1dea7a7b52eebe4h,08d7364f0b4f71487h,04b2a1dd770edda90h,093fbe2d890387eeeh,02f6ef1eac2f93a79h,09be58e974e2cba08h,05ae9f55d59f520e1h
 dq 00b96802edaaf74ebh,0eddbf3415744aa43h,0b9b218284a0b8761h,0e1e71c0608271675h,04b635dff11aeeb0fh,01157c2c6c05368fbh,07ef91efc27eb8f6fh,0266e421c88e28da8h
 dq 04ed793e6be9c3548h,035da05af1cbfca62h,0091b18828a538525h,04d603c868e2b94f9h,073170c2768420d48h,07d93d032faa30b60h,01ddc6e8aaa76fd39h,0f8441d00c0337dc9h
 dq 0f9ed19c44dece8d8h,0124a82972e7a9c33h,025859fac445ce95eh,0988cf3962b7d030eh,04d77a11e14df30ceh,0f794fbcd2e2d400bh,0c5485b2efbeacf12h,00ee7f3664eb3d8f2h
 dq 0753bd57448e40cb8h,03b426fd8af084d52h,04ce9ff34a8e789cdh,06d79b0f3efa819cch,083f72601adc20860h,06015181978b885eah,060687e2c7680607ah,06cde6600e885c8c2h
 dq 0b0e02e11d0f15edfh,062b6fb79379ab6a1h,050c6267074d96908h,0321c340aabc5c08fh,07c8dcf8d31497ff1h,0a34eeb83748719f7h,051cea0462685b77ah,0828dd55ce3c415a5h
 dq 0727a18bc93eb16a0h,06d3ea434f4ab8f36h,0c95479047f81e838h,0cd32a7f3ce8569a1h,0ef06fca0b71563e0h,084fee0129034c79ch,090233803665b8544h,0273aa0c89eeb785ah
 dq 0b705f69790ea4702h,0a13f3d20301599c2h,0904d74c78e69f7dch,0f1237f818a247059h,0e625e1e47b1f8614h,074b8a0f127e59f02h,080bdc7ebcf223df6h,0ad0933211f002182h
 dq 0e865161093fcce36h,0d7ac12edc477fd74h,0f063f500f39958e6h,076cbc824df443b43h,014efd2070bf6a920h,0d4ce727301265734h,0dd9e225fe25eb618h,0c91f44624ab0ad07h
 dq 01dfc68ee0db3beb9h,0f6a1622b7a56fb81h,04c4e890180e1c6c7h,0633e26911fc4c931h,0b4c40f9f3376d306h,08f9526c47ba9b346h,07cc4094723674bd5h,04a2ac178cbfba7aeh
 dq 05ba409b85559876fh,0a6e4bc92dae36df4h,0bd400eac1f88bea4h,0c9b71ee5cf295ed0h,094835674b404c385h,08811841a6eabab81h,0bdc3f29cd7d7d6c6h,00354d6c17e3ca9f2h
 dq 09bf873da918277dbh,05df11fb1636f5998h,02b7c174affd5f000h,03cba2c593aec3267h,06850c4da4bf679aeh,0fc4c8e1bad55e31dh,0b628c3463a1a2fa9h,0040023d3ad45226ch
 dq 0b7d8b32aa0cf6f4bh,0f196259a5786b6f6h,0d79ac20d8e6873cfh,05d0a243c671a66f9h,06cf238a5eb30b1fch,0f952fce5d670af57h,09d77e11b07491692h,0253d4848cd9ea07bh
 dq 06bcbef8b8cb81d6dh,0c4142f7d2cf64043h,05b72e523c5c42b4eh,05ba1ca85fe459884h,0ddafaf11e67b3c24h,0bd99ed8321278743h,02df81967f882cd1fh,0beab67c76d88b008h
 dq 011a0f797e499db32h,06f78d84f6188f99ah,01fefeab57e0ec114h,08c141b47656e39edh,0a1e44a01188b92c8h,0ade306459462273fh,0c4a50d96e3e6d4d6h,0472137ae5ae61e6ch
 dq 07677ab80d9cf9856h,072af5b8d7da2c495h,0c8ebc61fe4252331h,056768ca7928ef2e1h,0b657fedb7dca7e6dh,00c0f78e996219d81h,0c754a60005e53fc6h,05923a236a573b4f4h
 dq 0d39309853d1621f5h,0dbceb658ec38af2bh,03fd8c355084610c3h,040afd13f633a8bcah,084f74112dc958542h,0300dc4ee369a5a2dh,0a01302c7d77198f2h,0d5b0fa1325fcbd47h
 dq 0a21df44a442292e3h,0ff6ca780463d200fh,01ba3c6c71c4c5004h,041075d931bf9a13ch,0368ff4ec45844714h,0cd00522741e187feh,0998e8f810de5f597h,06d40cf4291791155h
 dq 0bc8cf9508e0df327h,0462a9e2722fa1ed6h,0700698fb69c1a3cfh,0e315e4ef96f44a6bh,0f703cd10c74571ceh,0e8a995921b2a8f50h,0d95702ce5759f406h,008221b8d5a88b9beh
 dq 03f306777de00794bh,03107d75bf21ee623h,0b4d02ab20d00ca04h,058b5fb6a0b3de996h,081b53bcabae797e3h,0d195191ce093b330h,04bb3a553ec0f5538h,01cce9809693fd9a2h
 dq 0431025afe442446eh,092659c85193c68a9h,0522cf40bf3d67a67h,0ea199a256e6690a5h,002c6638fe578a41eh,0d07678c3e35948fbh,00a09084652cb9d27h,033f2e95e25887978h
 dq 08d6b0eff5b0f67bbh,05e7144817c671bf7h,0a133a47e0d737f3ah,0783b4198b80f11fah,0d509a1a595345cb0h,02d03996561b9fbeah,00265ba5cbaabb7abh,0c53671e598c03db8h
 dq 0eb23c5bdf0867565h,073676dd804877151h,0cf213b374c05ac9ah,09bf18ffabe1a8274h,0291ac701f6745890h,00e164945f6664e04h,0d5f04ef7e855e41fh,02e59c6081ca161adh
 dq 0c53afa47fdb1622ah,0c345fb7e03e01fc5h,0c7e8d00f14ea91f7h,0b588fc186cb39b94h,08432d2d403ca43fdh,0a9377fc5ff952b82h,0c5cb7a98d26fd9bah,09cded78bae82c134h
 dq 01a2d2e5e243bfd6bh,01e20fcee10aa76e7h,01e1bd28c7e1f0148h,0b05483a373b4c73dh,04c9f51fce956de2fh,01eb347ee58cfac82h,0259208ad12cab726h,02a6bd77451be8f7dh
 dq 0ac937e423d3c55c2h,07d55902e92df5eb1h,09378ddc7bca43716h,04020811fbcb4155dh,0e0483b0c9f9856d7h,08962e2f2dbb93cf8h,00fda571b5d5b3392h,010ea70b994a4a3d0h
 dq 06b496fc0bbc2d436h,074fdeb011d12ff32h,027b3945006f0e614h,0979343064f90b33dh,02900936bf9d00e8bh,0af40e48d6dec2e3bh,0dc3523bf0bddc831h,05b6bc3138885208bh
 dq 0fd88dcdf6f8020ddh,0b39136298f319b30h,0be557d506227219bh,0d79667e292fd5c74h,0cbb210ed32d5048ch,06dfb1b7cf49ed0b8h,0a9fb56ee7ca2c157h,02352527842c99e98h
 dq 01234529be19cacf5h,0618c2a21ec5593dbh,045e3937e5cb96408h,01539978f2ea2ccebh,0d2863ce68e90d6e2h,0242ccfa56f50eb01h,06df600cc29fb1286h,0a4fc9c511e72d42eh
 dq 01308ad39b7ad4d05h,082e670320796187ah,0f7de0c5d75feb403h,01348bbc262ab99f2h,0ec75c731027dc781h,0e22db35983b23067h,066ac7e60ae895d86h,05b328f2c6a239f08h
 dq 0f6d82a4523343435h,0059415308cb2f203h,011127221dcb42075h,09756b3a3e6a80212h,03ec9381c2834d9ceh,0d8621e5e8fa57760h,0300f57e3447f928ch,03b47c91741e1667ah
 dq 0ae12efe2fe04c839h,0f67598bdc5e5bc0bh,0233fb15da615ff60h,0e0cdf1d020637e99h,05a77e0ef319a9109h,02c6323d57c9c54d7h,0950e0b20d52fced0h,094540a9146492ca6h
 dq 0987a455a47fe8db2h,0855b83d099902ce0h,0034d624ec1a886c6h,011b09f5778611135h,0221cd9190be65612h,0aff69854001a9be2h,0e02bfa09aa7e206eh,07a23d9618a7abecfh
 dq 0d3f18e77d65cef8ah,043bd2cecdf82a75dh,09aa1d88c9831a165h,0e3b70c856b938f79h,045d59da1534bdc4ah,074f30cb8eb1907beh,0b2abb786a3fef48dh,0c07b3dd9cd9a7b44h
 dq 0eb293388dc98884bh,0eb36b8d37824d3bdh,0eae999b95a57f1f1h,063e8daada3e74df7h,04ac6d090093a52c8h,0b31d6c6f11b0d998h,07da9f2015913d71ch,01d229e4b16aa70bdh
 dq 060b8976195c89b63h,0d70775aa542e1c35h,029c0efb9db9a79cdh,0b6eee450530940f8h,095998ea2389fac9ch,0fceb4a1bf01b25e3h,0d97d203cef25ddb7h,0a7fabc271ff2a35dh
 dq 033a4957d67b0c7c2h,093b49c63f81309aah,0d2bf547debe73c94h,0b46fc56c3b5d932ah,0aaf77fef1ddc4ba0h,058cf753042a76f57h,02c21edef5579429ah,02b8b07a3758a15a8h
 dq 00cd24742a3d9d2e7h,03ba16ec953130000h,0595bd8076841a70fh,080961fa41ba1fc74h,000fabddcabff5507h,08a7f5e954076068eh,05e6efc71af87de2fh,02581ed2317bdd0c6h
 dq 08c98289d89c6f939h,0b3238fde38d19912h,0ddfd74e15dc1a3b6h,027a61b9dabf06995h,0b766915625520426h,08a1c718292708b57h,0a6aaffb3f318fdf0h,0b5968da179c2c4ach
 dq 02a40c1abb899cce1h,07f94987a57b89d69h,0a7466bd77c4c5e4bh,0c57cbeb2414404e0h,0fc23127d0f7bdbb8h,0c6ab0301cbda94e0h,0ad1d6b29806ff749h,02a0a542ee35ac98ah
 dq 03314c5ee9c371800h,01863decf9b740bb7h,0921fcd9fb00a227ch,0176888394db6f552h,0632fa50044f2824dh,03596c9e618f60e46h,0d69aecaea6bed754h,08230eb95898fbde0h
 dq 0be201c4ee1316208h,078fb9464425da599h,0175d6a6fae74ef00h,0d55f62f9c76084cah,08069cbfa7a764857h,0b96351e1bc90e589h,0cc3552cd7228b9d2h,080f96f4d84216904h
 dq 093d2cad754028129h,0237adb79a803296fh,0697d1e3a3eaac81eh,0b048057af80fe4d8h,0592fc67a0bf70ea4h,04d822313f46ec67eh,05170ce217a9a8367h,062b5a0e8d0e31ac1h
 dq 026ae8e10fe01ca66h,0b432934845b3a8d2h,09b8eb9962c8aedc0h,0cd4e2c80f43a2131h,04ec0e5b1e8e8c2ddh,0614d96b052b4c8f7h,0226378bfaae79d9fh,0e5ad4b6976797184h
 dq 0a79fee84dce552bch,032365c568c1a6f6dh,00854c3594feb3cfeh,046bbc196e244ede3h,0ff38501cab33e0fdh,0815ae3e9c7d0fea2h,0ce7b6c0a9d7a6ff2h,08a45a123becd3db6h
 dq 0b0c8aa208ee46ca8h,0751fd1498406072dh,04a26ea93887f2ce6h,06450db76aa41adf0h,0a4811134748123bbh,0b129759d8ebc50b3h,08050b212b27e5abfh,0e31fb607c272a10bh
 dq 0e1d648ccbffbf2cfh,09396cd4c571b6a36h,0890b0117f4be52f4h,065a9c0591d7f925eh,081e14fcb89d44a07h,0c07d8abb9f198059h,048a00e45d66675bdh,0b2ef168171759e2ah
 dq 0bc8ff230bffd43abh,0be2186c0e9fd903bh,0cb86dcb144cc9220h,08d6f5a23a13dcbdah,0a301bdfa87ed66b8h,080ee7f6419b089f4h,0321abdbd2f293ddch,01f015c378f7fb620h
 dq 0e711db1b49b66e87h,0850a817e0ce287f2h,08a226e79976a3bcbh,0cad823f57f2dc82ah,0f6e3341e7d146204h,09d0089b4e6c52138h,03ebac50fe075766dh,0e3acc9dd715d2d88h
 dq 0f68bef3b42a2235bh,0e67d7a1ef8b45126h,053570d11e07db4f7h,08dddae195b068fd9h,0a26e50e5950d0f08h,04301d24028e2fe82h,024e449a541c07d9ah,0143da083f1e20b3fh
 dq 0fb54cf73ae2d1f0fh,0a1f8a4970a476732h,0d04f4764ae5bd7e8h,036ced780ffbea387h,01d4fcc9ec5862afch,0d67067706554ea32h,02d20773e9182c52fh,02478eb5e4b358f0dh
 dq 0c8fa55ea24c04ff3h,0c4f61d44528098e5h,0dbb10a336e1262a2h,060fb2ff9a22f224eh,0af26fb039eff89c9h,0eee5ba2e27aad592h,013e9fff04e18c5f4h,0052c1f2df991d813h
 dq 0dffe94b2f6926e2fh,0702ad522564773f4h,03680c5a670a4ac9bh,0ea2cf40cebf1c47eh,01a0b2f7448c42d88h,0e97d123908233b38h,02480b829ffd64605h,08dbb6a8746e109cdh
 dq 0614f2fb205abf34fh,0e7bd3d02e308c2e7h,0cd679d4941f6fbfch,00e988f44fc7fec9eh,0dd7f91d7becd640eh,041b0075bdb4d03d3h,05a47390d930e3357h,0d9ecd26dc97e1174h
 dq 069029805a109c0cah,029fef32d328b56d0h,0bd69ce4ad710c4f9h,0107ef38c2951ddf0h,07d8db1f4d9602f13h,068026ff73a3f4e16h,04b5ea7df77af372dh,0fbf255a0b6da7b06h
 dq 0e643ef9845cb544fh,0a28aadaf5dbf83d1h,068cdc792a322a509h,08a018ee86ceb6253h,050a12ec372a53ff0h,0bf57c897425ebcc0h,038bee5080a9197a8h,0e6077f5fe4eafe5fh
 dq 0c4013fee29596cc8h,0ecaa59e76c68a306h,0707b5cdcd31ebf81h,0ea4319b7614933ffh,0038ad5af3d9e23d6h,053483830ce1cf42ah,08326947eca47e58eh,0c2a61745a66a2ec5h
 dq 02997d3fe8a7d9848h,0c2da20e43b0a08ddh,09163bcbc6a878151h,0b462a82606f28905h,022657fc077def436h,0908c448bb3ff90d6h,032100bb3aa3c8194h,0690f2008df06920ch
 dq 0eb713bbaa81c9238h,08f6af2d0c51dfe20h,0d5ebbbc44b334d25h,0f5c3dd514cf540ebh,01f523220a921f3ach,086f1ac83d547db07h,0f8ebfd787ec909cfh,0047be70132ba54e9h
 dq 02f400af7f8cf8172h,04d2161e2a14eb3b5h,0158680ed983d1e82h,0a88b7d682a0f9863h,06d55c4916a38992dh,0768b1ed75af1fb0ch,0f2ba3e49c563fd77h,07c58c8f0037ccce6h
 dq 09ac4a69a816712b1h,0b77ce70ae37df579h,04447547151a39d2ah,0fa93ab65cf14f617h,0ca77f21a8db4b1f9h,037fa15edd8e311e9h,01d9c029c00ba5bb3h,0646c8239f1043156h
 dq 014aa41f3bbfe6b6eh,0c33f48aa5248bd05h,051a8537806b3faafh,0b13858c4a4863034h,012e919905a575218h,0b2472ad9cd8b7ffah,03915652f0d026dabh,09a044a1a3ecc6f34h
 dq 0b2c462190d4eaea8h,05fa6481f3d4c7230h,001d316bb6b116bbdh,05cf07c461ff1c86bh,00ab3db39e229d2dfh,030f7ce5dec702a97h,0e1f91e19ccedb58fh,0f50b5d80b4c6af32h
 dq 099e98d9be9d8de00h,0ebf70824045887cch,060a22e2b9d308d4ah,074f8a10d2e01a8f3h,047d7e856025c476ah,08816bf339079d7a6h,0aa6fd7fff4ab1ff9h,0f3b8d4bfe7a41e77h
 dq 0d42fe340b462643eh,0ffe2b22bcce051e9h,0fbb7c814412c7588h,000650044991ebd7eh,08a7a75312a4cb317h,0603e393d82e0a856h,0af14286f19637014h,0960302bf04c6d043h
 dq 03513b5ded20de7c2h,04177b2524c44fa23h,0d01c98bf54ab05dah,083a86396f72633bdh,03b436ab52623203ch,0d343b8f633c2da5bh,01e680f0ceda708f4h,08c7b566b606a4674h
 dq 0f4cc1042a963de54h,03ebf7a7b447d9540h,0c65aaadf512e6332h,090ca3e7017622fb5h,0c691f97d0f8bf179h,02b6e31d20ab30ee9h,02865cc3d485b9c4bh,0b15390784d578927h
 dq 0a8203f9946f39711h,00f0d52f91a8c4188h,061107b1cae84e3deh,0acd313ce44aa6f29h,0e2325c13b80c08b6h,0150effb3f2c9f313h,0f13d5671d7de4d95h,0ff16012d275d0371h
 dq 0e424ab0bf92f5850h,02a7c2e7e78fc09a6h,018296d59d90951d1h,0bd11ce6177b4097bh,018eef408c548cbbfh,06bf777177e54207ch,005af2f6f11d1f545h,06206565ca376fb93h
 dq 067eb5820654f6267h,02d47466ee11e0f29h,0ed762f6c5a0d4fe9h,0df94d105bd6d09b9h,06532d62d244bf91ah,073512a9a114eccfbh,00b4c932d602f2499h,046ef681a7d95c1b6h
 dq 06d4d829ac4d3dc63h,090aec430c98a7d10h,0ffcb1ca5a1b0d147h,0015ae355b2c36c52h,0df76b6fdb87fc354h,0fdb8b80742a84ce9h,0fa85a8adb94327dah,0ca8a31e7430f88cdh
 dq 05b88d7ddc9b44221h,017e0d25d709b9856h,02b6a13b815c0dd78h,0a5e98cb82922021bh,081d2e0d77b6d62b8h,0c741c93513859839h,05a23ebbe30843323h,0aab9c8b88b5b2041h
 dq 062b3f9a2a8f6c87bh,0e29ebde8461045ffh,0b546d22c7fe55e91h,09e32b073d089d2d3h,0f3aba191dd8bcdbeh,0910b59c0e720e865h,053196f2977db5ae9h,04a606de8a4de0386h
 dq 0e19dc421da4d7c95h,0598f77ba46d5fe18h,03baa729ed6e57904h,041236bf65ffa2014h,0fe01e50de8b371f3h,046edc4bc0db80f7ah,0547f667f26c0c368h,0f92c912651c88e2ah
 dq 07c9847dfdf521788h,04095f6d0209fb10dh,0b9b0a50a73c41fe9h,04d87a106642a4a7ch,0a49112e5c9987f6bh,09d514f94109d9bddh,0ff126bdcff437175h,0b3e063ec1d5cfb6ch
 dq 06e2724703f1f832bh,0acfde8391044e47bh,0e547509099012c13h,0afb15f81b590d25eh,0200fe93f06e81725h,0d4ef54eb078df4bfh,021d5988559967dcbh,0a8e1013c7ffbc1aah
 dq 0c801860311911357h,074894b67d0be905fh,082aa360111a85fbbh,0b9479a56de9632a1h,0dbfdbf34b69a0e77h,08a039205e3be9cd3h,04fae669b788ed177h,029953a11e04555b1h
 dq 0aadc7583f2db2615h,06dfd09b9ffb9a804h,0662291a3bd56dcb5h,00700dda908136b00h,07956b6839403deffh,05dc232c8f24c2db9h,008aca464e12a7b4ch,0b72f38054af68da1h
 dq 0e59b738d2cd3729dh,0dd8704fa4a5a7518h,07cb1809f28a23503h,04f65b54859d99e92h,00b0463b1841129f6h,0bc6cc07d70a15ec4h,0710cbaca2a61c113h,08cf0259a60d31bebh
 dq 090d4f2fa6d9283e1h,0f7a3be42a641cd05h,0bb8bb0f6ffda7b58h,0d5535926d1ae41e5h,0d00dcd8788d477a9h,0bc571cf428deb023h,0bf1d9ac5c014ca11h,0dbf55a3577a428b5h
 dq 0956b6fabff6c10cbh,004e4a7b4f4ab3c7ch,0f713f584ebbab87fh,0fefbf80dc6698a30h,0287b1b40f8cf11dah,07a3d138004862ed0h,0b64b87fd2f1b825fh,0a06c7bedaae11e42h
 dq 0dae4af6ff94658b0h,0d7ceabd26caa54e6h,00765c4a93f4474f8h,03824e5f886a12e39h,005b1ab2f2b6e2b38h,0cead6996aed592a4h,0cbcc72fc1c7fc777h,080f34e840ba28655h
 dq 0a885e14e9f7c3bf8h,018e3e6f7bd35ef10h,00ac6d3211a26d33ch,095c0a49531c30ecbh,0f5954c44dfe39909h,02f715aac3a2470b6h,01b44d26f791bca34h,0a7ea839da8b3389dh
 dq 0320e50bb5ddc5fadh,0d84cd171a36cac66h,0e6bad7b11d5d5fcah,03130cc855f84ae6eh,07eaafa0a2abd16f7h,00154613a7c129096h,067e87495166baa10h,0f50220668f50389ah
 dq 08a9a82ce592f67efh,031af0a5a15ce928ch,033648a344f992840h,036019ff904903fb9h,01a0a1fcec64d6623h,0dcd115fea3e63e64h,01bb6d74525e49c9dh,02079d48569c4657ch
 dq 0b75fdcace5200832h,05adb469c206584ceh,06206bfe6d9398bb7h,08284fc212ada2adbh,06461a4116a9686a1h,0ae4ae24dea79bfbdh,00d9d302f3a60e3cah,0ab87382b90169857h
 dq 0c1c58ff9030291c0h,0a181a975e85eef97h,0ce5bc1933dab0116h,02de88b8a31219c93h,00995cedb7429e24ch,006048033863f5d60h,0eb2b334e427f0f8fh,01c4abf4f4230da71h
 dq 08e6d667e946e6592h,0dcb16893b1499649h,0fa482f6f64d1f712h,03c5753af6336c700h,0c078e84a1f66d664h,01deafc265706c5c9h,0d4241238a94ff04bh,015fdd7a8f21d0f65h
 dq 02c9d486317be9b0fh,077ea48a89ded17b3h,02d5fafb9d6ccc091h,0db768c8f2784a8eah,052fec5a0c1cec9ceh,0ee0dc5e5c0baf7f8h,013c2f4acdc55ed92h,0aee728612e3cd984h
 dq 0b97925dbc6362d77h,0d4de4a62ea13b9edh,011bb05ec131caceah,06d2257e590ec1d08h,0623d3d0c258124a8h,0613a4c288aac6be4h,074f879ebaa0371bfh,06802be93e54fa3fch
 dq 0c9867b01cad8414dh,0585c1426129f388dh,079526f9492a3ce13h,0ae4c07f0f90fe04dh,0fc278ca3010381ebh,0a840d06f967d06e4h,0244ea8c347e31129h,0cc5a373352446f91h
 dq 03b2d358dcf7a345bh,026ae2f7bb397fabdh,06e4b8e37dc059408h,0c904be90dbdf7ef2h,0585653ed076bc619h,00e73ea0f826890dah,0185164853c8b2634h,0c23b0b9ed293fb04h
 dq 08e7bd132f57d60cch,0764034de4bb22b47h,0a353e6fa46a65946h,02ea31150c8c240b1h,0d635776c72524140h,0a0c38da870fa0a21h,0afdc84e417aa3731h,0b62e6bed3f7e13ddh
 dq 05afd7ca5776de6f7h,0f421d40be2c87c15h,0e8a1a45af67d546bh,09d557b7211726a45h,0adfde72087f93a54h,0e20ec0250b2d6a23h,0b7203e26fbf59220h,00fb8b38ef256d207h
 dq 097f4b8303582dd29h,06ec82f52843b73b7h,01f43526dbf7e6effh,0907855750ded445eh,0f71f3c4e9ce0c5dch,070ee2fdb7fb6e809h,0d287852c2c647904h,09b33d7fea053a99bh
 dq 0568d1b2fbaae6489h,04ce9a6421b7d9120h,05dbc8b2b4a06f39fh,052dc3eec2a5cf680h,0f349a17a9216f1ddh,0ef79c85a0e68af0ah,0aff44199af229eech,0d5e94518011b9019h
 dq 01ee83bba7aeabe20h,01ef02bc84a9f7192h,03e0aec111be8b1cbh,0cf42c79c74c2965eh,0541a8ef19226ed6fh,0416d56d19fe036cfh,093751d65e4edafa5h,0975bd2dba62674dfh
 dq 04b85a7dccc034d11h,08150126fb957c2d8h,082a37a30c998e7c9h,0c78c8ed34b691bd6h,08247f2b1145a6939h,02961572667456e09h,06a99c747df162058h,09c492f10c11067f7h
 dq 061bc00c2da37781bh,03e3bf4a3eabe2522h,00f2e5fb4ce03e622h,02cd708dae646b2d4h,0fa1e377b5e1422ceh,0f8a4c472ca85456dh,021d0a14321cc33b4h,08b0e088162cfed42h
 dq 03548bd85b4fecbf0h,06e390aa76419fe0ch,0d7e528d11c021848h,038cb24960f2193e1h,083619a122d46db54h,0d7b931aff6fc9a54h,0134cbad53fbbf002h,051adc3bedc05356ah
 dq 05c44921daf3a98ddh,02563869c86484bf2h,0afcf57fca7fe5b1bh,0dafad4846ec52826h,00e01545b72d6ebd6h,0e60e31d1fd0f1462h,0f901fa00c9c8118eh,08cdb5a6de5c14703h
 dq 0c7d5744c42e35b8eh,01e09c4b33ee21a1bh,0da24ee139aa66197h,05b8f531d107b1b19h,0577b96e96f68a35dh,006e401ea4290237eh,085cf8ec504e278a4h,0537026d664b20fe5h
 dq 0b43aba0a7d9655c8h,07688f1ac7d1f3c76h,01a9891f23d1287e2h,0e593949bbfd3a612h,0e2bb9f544e448cb4h,05553988cdd39b45eh,01ea10d4040f23dd6h,0de3297e19a9e10e2h
 dq 0d29ad4b9073f807dh,0b352c5d931eacd8fh,05cb1effa098e05e1h,0e770436befb8f515h,0bd7124a4baef8d05h,0dafa9b9e38251e2bh,0ad26c7877c54a2beh,0fd49a710301c14feh
 dq 083a10b8decd1d094h,00cc406dc2ef129c4h,0c795afa9e0fa791ah,082f04e1b09920a46h,0453e17145a5116dah,0f85583e3afed7af9h,0a9c214c73787ce3ch,0d4f4c622d19adb63h
 dq 08ee2496137a957dah,0d818169138415fa0h,028538264f637e8bdh,0d31f1bb3d29c793ah,0a32baf9aa917f218h,06804309e43228638h,09cbf22ad14a309b5h,0adfbae1195d277d7h
 dq 01bbc97064f527504h,0e61aa48044706966h,0dc44ebbfafe6139dh,085a23216342e7e0dh,040862ddcc32fb7f0h,0f80e29e016fcf6f7h,0df45f91210d747d7h,047e194109fc9cee6h
 dq 09d76808fb00ad4a2h,08a97f1a4d3a59bdah,0e8a0f8428162db8ch,09990ca5b858c4c54h,08382402beb6a07bah,036a8c91cd14261b1h,0a21150bdd3bfad36h,0395a6ba5e47525b1h
 dq 0f9697a13bd3b050fh,0e8ad3796856cace5h,0e27d1fc5d40a42fah,07aea8a453b7f43b6h,035d08fa0112307d8h,02219b9f55638fa2eh,0aa4bd996ee3f80e6h,081bc1d2436a9bd93h
 dq 0e55d27561cc279fbh,0218bba552535d511h,0574f8cc6646c3574h,059097eefaea3536ch,025d95f5f5810903fh,00f9564ed7b5e9f5ah,0dcb2ba6badd85db4h,05342917b521d21bdh
 dq 0b0c9a65b9a65dc83h,092ab52820bd20ba5h,0648a75bb1b4386b8h,0e52f1ca8a9427d35h,0bc5bc16e5bb8f0f6h,0ae95821ed67f57adh,0194033a85e397427h,0df66f779446b5da7h
 dq 04b2d1ad7c6c16ba0h,0ac77ef8d4b52133fh,029f0bcf5f27ab1eah,0fd983ed40bec640eh,098177303dff70ef9h,005cbb0ab482db687h,0c65b7e4e7cff883ch,0b12906763bf2cdefh
 dq 09854713d251b183fh,09e6fd8ad69608178h,0a2951237aeebd2e4h,041e52e0098ff80dah,0df9cf3d40d1d1029h,06f5bbbde45426d7ch,0518d9b844c9f4846h,082f1e673caa23e6ah
 dq 0645cb9c00de94481h,045f886ed3883a349h,0881541f13c1b0423h,04da0136c0d710ee8h,06f2e0a39aa8b34e8h,0cedfa8650bfd978ch,0160ed8647f088b26h,0b659bf8b20f6a835h
 dq 0236ac525477c7f7dh,0dab1df7af4a1ca62h,001e9a94f19e8589dh,0062e59757e719b23h,013b877d90921c4f9h,088361822a32cd0e0h,0baf7c06177f3b4dbh,06d9268dab786bdc3h
 dq 01de0c44f15c029ceh,0b97c8dcae142a1a9h,0ae2376c31a162d38h,044bec6fe8ad13cb6h,0781dd0ef2db12938h,0e631ce3aeaa10623h,078e6a06797347fb8h,01f107b0c092e8243h
 dq 0e409f469c34f5af8h,054636d708a67ae42h,0c56814bd05cc6fc6h,06203979ec5e33ac1h,0854502c4a72400eah,036676e545bd8d742h,043b09f7135e98a60h,020b02b3cddd1d413h
 dq 05225a656c5da841ah,0dff4ec91a4e53a14h,05a0d16936e1c3448h,07645637dbfd15050h,02b0dcc7a4d177429h,00af2a2a623f2d418h,0c799ce02438ee49dh,00400000000008f73h
 dq 0d62a0d4cd1fc4ac8h,096af7c60420999a9h,0d41619d036d9b5f6h,09099adec78caf918h,0c1330d2ebd84d1c6h,06c6ae0d6db98cf55h,0eeed3afd6df5f211h,0498ee81f237d37ffh
 dq 0a71e331f60097ddeh,00e6a03b4f3d688e8h,0bdcf4bab59813865h,0adeba15d5c15ee06h,05ac86243fc3aae68h,0b2e08666c1f7d78dh,0c13e9c80cf9f5aeah,0f34e04b625b30773h
 dq 02d26125f6e99d818h,080ec481c5835c478h,0e41adff77440fdafh,08c333ba821065050h,0e48617e01a0b2f04h,0b23a6b8cec2cdd40h,096279fd2596441b2h,02857bf70fcfc95c1h
 dq 0f10c82481c14fd45h,0f280f983f6d56bf2h,0b0e041526412dedch,0c8f60bb6014d8b25h,0c399a68b28e22ac7h,0c73399042c033868h,0d13eed25a1f88c54h,028f38660767d02d8h
 dq 0b1670a5aeb8615f3h,0b6e4989247e97a79h,0a6e17a8ef8f2f032h,0b87c2d662d95771bh,0ff1350d1c82bfb7eh,00792cfb873b269c1h,076286eaa1546ff53h,06e291a9667c5df95h
 dq 0fe2276e97ff99276h,0e955e4aa5234e6fbh,087832e9a5904a08ch,05a654d081a479393h,09e9647079fd89a00h,04900d63526b506f8h,034b5592cc0599d1eh,0a45a38244b9977a1h
 dq 009e87590ab5bb5d9h,0934e8093e6777be5h,010fdb7851e7a975eh,0fbd22a55cc569de4h,0102d373bd82c9bb8h,07c844fdbf439356bh,0304443201d245492h,0d2ec6820185eb3b5h
 dq 082976ac838dcca31h,0dfbf1a323d357cf3h,0ce6b20f193abb40bh,00bb44df2dce01d06h,04071683fe3313fdfh,0e7e1bd45c203c53eh,09fbafd0948a921d9h,0eed317f4ae4113d2h
 dq 08ddad0fbe6ee0c75h,0a8cac872efe225eah,0d6412cf1a7723c3ch,0b15155c619097761h,04dfb88c0552e7880h,0689f40517cf7d48fh,0d0862a94f263f66ch,09d7fb30dda2a600dh
 dq 0d9b850977cfd6bf6h,094df29884a21d86dh,0084cf06f8f1fe866h,0b6f4d3499c8ac62eh,0b04d2cba5d619531h,0604ea6d652577c44h,03c63d234899e6ab3h,0361515dd07ff8e37h
 dq 0ffa8e7b37b698ff7h,0dab7eb12c7ac9cfbh,0c501dae99a5bb334h,0b8d3aeef8874e13fh,08bb0d0a894ede33bh,04700a15e660e184bh,0b9cce193fcaeca49h,0c18804077a91be93h
 dq 04460ebe16b8fd424h,047dc1d7af04da5d2h,02a9378a3cd3dfb68h,0e3b6a57536b277a5h,0c68bc910e185346fh,00afe9dcea3d09416h,0d14f1d1c7ee503d0h,0310c98f984964450h
 dq 0503eb1971157b8cah,0fbaadc88e874be97h,031afbc18d9078f49h,09e804dd548d74a89h,0b4c6713cb6f7ff7ah,0e5f413d5ba2f2f17h,0aaea469e5515c090h,0e9dfe26248cbe7a7h
 dq 087d5ab6ea407e8e2h,026ae7076399ea1aeh,030a5cf05433da53ah,0e0283788d8d80f8eh,019a30c8153da0143h,0362ec72965d343b8h,08d10aebae2759b59h,0732a92a8625363f4h
 dq 0375da9f6d9262641h,0fba6dd70fdfca31bh,01a545fbd7f835ad2h,03adfe5821a0d6a28h,0cf8af06b7a00071ch,0c773eae37da7ce91h,07d454307c29cc59eh,0f97fec88ac37901bh
 dq 0603c134ef6a8dda9h,01aa80db526923068h,0cb0e51ef133bc459h,0542364491e6e23c3h,0ed55f7e103acbd74h,05ed68a9efaf2945bh,0bb0aa34e043c875ch,0fb24586a35430d5bh
 dq 02fe6088ec3996f6dh,0dc288f219e0f587bh,0a3d378992ca07dc2h,068e5cde4b1977da0h,0bc23a349189359c5h,0b856817f66e08e3ah,04156f93fe1d42fa3h,0aa4afd6c9e99726fh
 dq 0c10bc0112620ee20h,065bae8ec31b6c735h,0e409b60094434871h,0740df46c55193fe6h,01409bafc102f0ba4h,028393e9c864149a2h,0490390aa78178d14h,055846decf414c599h
 dq 0ca275848f74b3aceh,0652eaaebbe939413h,00e77424e0416a0b1h,03fa021254be97e27h,060c0389590cd6af3h,0ef79998d37d6c10eh,0111c39fd098eebb4h,081baf9e603e120e8h
 dq 04cb341510a76ba65h,07b5191f0c2c0ed95h,00bedf4580a70acf7h,0525c67079d386f84h,05c800f58fa5ac838h,00787a33b15fe5cd4h,006971ecf00aaf5a0h,05362a8b3ea31f4a2h
 dq 0a5a68b814f55152bh,0bf5f14264dbc4ec6h,0405cc6f65c1af268h,09c4d041d4f80abc3h,0058127342847ca92h,0af60cb40b8856942h,0df38ddd80c405e1fh,0b97ec5f82dcc0c4bh
 dq 04da2b9369a47452eh,0c90d8e1e0c6a9afbh,00857a11fd27a2730h,0f506d673b3515151h,095868ad8a0a951dah,096ed0c44f79d682fh,08198cf91fb7ce3ffh,0d22b406b70371e49h
 dq 00730f5323f9252d4h,0bd924214b5758558h,096612241ca553126h,004f9755bb899b79ch,0c75071147c97f265h,0f156d3b4bf398309h,03cd727ca76c31402h,047f75f879af32eb5h
 dq 04c3570928de0d24dh,00fb3810f9a705c75h,09efa3a89b5c37a41h,09cd243d880f21cdfh,02f1f90c36ff5a01fh,046923f8ca033945ch,0e54758c0e18b704ch,04fbbbe63cad20e14h
 dq 08f56413994ab770bh,01c59c3ce4610f893h,019347d26ac162f16h,08dea9b7f4efe41e3h,0084b757b7eb30231h,0049a6a84e1cb891bh,036f1830de6ab6439h,012f71c62695eb224h
 dq 0f46c15a5387bd3f2h,0c3ba4c0f90d3a77ah,0b3fd53168a4f3f5fh,00e48a0a538ed54c8h,0ca171b5a39335daah,08567eb7c7d7b4a5ch,0a1b2051311d2cf7bh,088dfe6ad79af2d73h
 dq 06c8243e5ec4c31aah,0838cb9992f29e60eh,00ff6c47a5768b260h,02ae63ace5cd443d1h,0be4cffef27f2b008h,0d4ed9ec8924297bbh,0a8a6a8a1c51525b4h,034ed7fdc5023de9eh
 dq 0d747758fa3ad902ah,0d826a9f8b628a55ch,0cb4834508f5a6278h,0293da48dcbf2da69h,092558b46445f384bh,07110ab37620dd08bh,0a5cd9c5c2b5d5033h,0041c60b52b0a3adfh
 dq 0ecf03e25a6071fdah,0ed9e174736753ba8h,0bcbccc4d09dab7cah,09b6281e77c5bb709h,0153cbe1c16c5f8aeh,079e564936deeee38h,0c55a82ddf62976fah,06f149e5e1ed06e3fh
 dq 0291a100494390d9ah,02756ea4004b4349dh,0526dea159589c64bh,0a1803c955b4dde30h,0ed2404f055bcc3b0h,08057e85417eb1ab5h,00f48e1834415ae69h,0b2c55e4db641fa67h
 dq 08d95176d589b8828h,07ad675540cb2c484h,0d877a6c9a03daddfh,049914823d3bb7ec0h,0b374a932a2721320h,00d3cdba227500243h,02f108f0603459486h,0b5667b6864d8f906h
 dq 03c45ae554f020141h,061f81f6509aba348h,05fb397f41ada1c9ah,006bc6b1e0058b727h,084c78b9a5e034771h,072ad84a9df2fb04dh,0f4fdb1190e13dcfch,0e97803f60ef54895h
 dq 08a7868771c77c8a4h,0226d8dd57d9bcf5eh,096b75756e25b660dh,091673bfdffd61e47h,01381e096032768b7h,0f17e3f75617c23bah,0327d0995ac1bda25h,03b1e8a777f8df02bh
 dq 0583ee33f206f74d2h,062c6e5b2a4ecf021h,05fb7c6ecbbe4bf63h,051da43607c07e462h,0dedadcaeaaf84bcch,0e3d8fa6968869083h,08051c7f58eb5e58ch,0fcf2095b953d33bah
 dq 08baaf8e4950d9363h,050524daef462d05ch,0421cfa9000a99c51h,08895c1deb699cc33h,0a9735661f9dd0d5ch,00a66c7eff5090c43h,07ff0a2fcdca3c9fch,09bad6d21f60d6597h
 dq 08deeb8195e1c1ad9h,0cff84e544b2aeff5h,0838e61639d139c3dh,0b1debaa5b6f4022dh,00d3802b0338387e5h,06bac68f779eb5e94h,0f11806f7c200354eh,0a404bc482afedff8h
 dq 07d06510458abfed1h,062a2a3c7904e5c8ch,0b32299496e8ee281h,0de9f429e4f3985f3h,067cdea4d9a23f197h,0d4e464edbc089745h,0193965e3e000f45dh,07404286c60cca29bh
 dq 0a16745a401be6100h,08a02903b6daefc98h,07004ceab92a3c4b3h,021737d4485aed7b9h,0bda818518caab306h,028437ab1486e7a3bh,03169f1b350d9f6dch,0f90bf6cbc88b7615h
 dq 0fb1e51622435af96h,00d3ad653825986f4h,093f5878a5e4b4d07h,051da85f4bd5757a3h,00d9082afc240c8e3h,0ed212b348dc4304dh,0bab9b01188923952h,0516ec66aed267430h
 dq 07617ae834006d7d5h,0593e2794f51513a4h,039b9e800d1b050bah,0233f08b5b58c0ab2h,0f1077541e95fd7ceh,0ec7b05ae34f3b81ch,000004d0c059b61f4h,0a768ec01fc0d0000h
 dq 047954593de6ba0deh,0035625d5c1a5f2c9h,04170b1b64f84cce8h,0579431b1ede8c0e7h,06d7d3451ed56c493h,01fbda140f1ce25a1h,0760542ac68cd67abh,042e2b448212cc9b9h
 dq 0fa342d1f8879ce1bh,03578df595e8dcaa2h,0f7a873a01735bfd4h,00450d6d4ef1b4803h,0dfb88ff28904d57fh,0c2197510b8df698dh,08b0d907a915ee053h,02372a516d0e0bc22h
 dq 05d08517df07a4a06h,0db58d1bde57c9501h,08f18a5f0902260c3h,029888dd8c2c94d59h,0aaba27a872f4871ch,0d208f45d3c07a9d6h,0f3d35e93bd70a152h,00e504c5397ea4578h
 dq 02bf1fb70b32eebd2h,0a38ba80786982215h,01d54041d16a59092h,042b76ba15f312cedh,010c028a0a92f9545h,01453a14e92b5ed04h,0ae9d73c57a07b90dh,0a695e0a3336129cdh
 dq 0b5625bb07e514a41h,00b890fa3d28a957ch,04cbb707bc8b0ba52h,0d929fb2305f2bf9eh,04b86e8851684dc2ah,07f9d3f3f3ff45af0h,0378a1f45bbb67c37h,0be182a79b4710fe0h
 dq 098c4184999fea212h,04d044319a0bab862h,07cf5be5802b85ae1h,011711ecb3386fd13h,0ff12812daa0edce4h,001d3a33a01383b4eh,03f7d6e2cf3b73638h,0b4751ca602f1edb1h
 dq 09f09f6f3af3f6b37h,0ce92037b0af4a994h,0d7223a75b00818d0h,027965189c07d91f8h,0f844d5b1cfe864c2h,00129b0e688be720ah,00b8746713c92f55fh,079851843243e7a24h
 dq 0bac9aafd365dbae8h,0ae1090063fdd948dh,0eb2b020a3c47b0b7h,0f518fecc863601e3h,069bbd87a4f21af87h,0c9e3681808be7a92h,03f69fe6ab7c7ce34h,08b6c9fc459223235h
 dq 0f59259b089b339c5h,01b981e37f124d5aeh,0d7bdc4e818c01447h,06a1006d5594a23beh,02b843534a0898b09h,087f8574b733554e7h,038f048dd01a11404h,002d515fff9d7ced2h
 dq 0d39cd79c80b020bdh,020cc4c10bd4d2c94h,0be696ee57d094faah,009aee30b4a9b276dh,0b8fb7efdf56d45c7h,066204254f493a243h,02e05cf71d4f279ach,0e367a5a81939f6a8h
 dq 0c8dfe1577b1f069ah,05e00bd0a836f7cb6h,0c92b1d9aab4302f7h,0879b513b50c21each,0328f986bdea3c869h,0a9e66903ac3e3118h,090ae388ae392841eh,0024de355d2a5474eh
 dq 0ef1eb654182376d8h,05205126d847c0adeh,0c7ecb302451c6f75h,0bb3cbd25dd1116f1h,0680f09c562dc20f0h,0a1aa90559c578307h,0775f6f70221d0d53h,0619e17b5b1efeb56h
 dq 0e72e1e96553f0afbh,0c5603ccdae70ab60h,04fe428d6e5f4d817h,09ab9ec1b0fb7210dh,078a3636a18a12e85h,0c32dd094a15a9d93h,02831d600eaf47ae1h,08502429b46a7be00h
 dq 002650cdb1a0468b3h,0b84499f115c685d9h,0fb61cdc4b3cf1617h,0ad79a72ffb17a736h,01c1517682f8ef440h,0b4d92266a89a8c55h,0501680bd7108bfbah,08d8d15533fbefcb3h
 dq 000c0831516464a72h,0d4a03aeb0d7d4a5eh,0b459bfa2f95b9c26h,038c45d8a0a24b37bh,02d1cc11be76d148ah,056dd90d5a957051dh,071bae836f788daaah,07f71e2d7b6d34addh
 dq 0aec73ae60d0e9713h,00f86c5c62f7ffcf6h,042d1fc50e59e763dh,0885897a5f23ee17fh,03468799c31dd6f08h,09c3ace92e7edb1d9h,08c56f6e06f064e81h,0eb82ef113e6bd227h
 dq 021cd95ea9740718ch,031a52735ab86092eh,09e234d0b50add821h,024fd3f7ed77919c4h,078b75ec022c67436h,050063d72e107b396h,0e37717fe82cb1f42h,0cd6813dcad1b6290h
 dq 0c8fe5f34917b85a3h,0e0fe4f5f6ef1074eh,0260bf15a22a6a654h,036452f3eb6b31ff3h,00611a7ee7cdfd556h,0917205b61795ce7ah,0fa03f9cc301db607h,0756df29f29b833afh
 dq 0e7d6112a4680af5ah,054611d654fbac87ch,0f2727d8f824a85cah,0d9b02e08b10ee42ah,0fc181301cdc38ed2h,04bfb1410bb544ad6h,04c0f7e77424c4181h,0b81d19734c807918h
 dq 06b76db4f785c333ch,0ff32ae1111d8ad95h,0d42caf99ca96f714h,07e607406fff80ea3h,0ec023c2b3e3fae84h,0380cb7844c0fe175h,0147c32d758c7204bh,0b354d4afb5f9c2dah
 dq 0dacc610ab6198c73h,0a2bf3bf65eb7bb51h,0651c172683cdfaa2h,076809da9bdbda1afh,06f320c75598a3d1dh,0bece9c65e595119ch,06f7758b87686bac4h,054dc5c37c9c3a67ah
 dq 0dd22d154fa3b7cc3h,026a8b7c4cfd74393h,030ee3551f9e66fdah,0d339b3715af09b7eh,0974fff151abafd26h,0ed2d2ab52bb23f2bh,066bf7ca7fe201482h,0571f0f233e3e7d9ah
 dq 0871959e60cfeb164h,0cd4f7a7687e48871h,0bed770c0886192a4h,065851c80daca7176h,02f0c49584d402dd7h,07470a948d9341bbeh,01b9c4e9c0092e9a5h,0e809b6b5e84da613h
 dq 0e5212a1fb6c3ae49h,03a2ce5188c0708aeh,0072b9cb5bbd38796h,07ab5ba7a6b4188e8h,0a2f7275eb8f7525bh,0e5124c459bf7fabah,0d10174d32dd06efeh,0ee6c605a6779a410h
 dq 03a697f52e2748512h,090d66e5c1a045f8ah,0b657cd7a01a6e877h,044689b96e37cfb63h,015c08be314b306bfh,0b53fd6d4cc03e585h,0d768ef2196ef7a2ch,04da8ee5072efa63bh
 dq 041cc2e8e992bd140h,07c623616a569bc6bh,0f42e88dd34ed95eeh,0ade775af6640cc96h,0b02add2a88efa438h,00be39970a91742c2h,0950cf7aacac66d3bh,0c619461ff349e86fh
 dq 0ff4ace54effda0c1h,0f0ef70d8215299b1h,01b7373c4ac82b068h,00d4b0dd1c19da1c2h,0eb01ab8dbb212c51h,03f18c4c41af44e21h,0f92e2c1127bd046eh,0470ce7a253364bc0h
 dq 07369e6f3874168afh,0e1718bd202a29739h,0279905a32ecc5388h,0728323e643e32195h,02e2b10c7d5f29f7ch,083df60eb91f717d5h,045b04de33390bbe0h,02668df3e6104f92dh
 dq 03e059babd6ec1634h,0580f1278525c2157h,00e7c86c82d9659c1h,0b5365e001a4f7d9fh,0e48c31b039af1f1ah,07a4198c72b719760h,0d4f043713bfe2379h,07c292919e3fe9116h
 dq 058a458f6760f3befh,069f7573e94b7f131h,0c2b6a4b9706d691ah,0613714dde6860ddeh,0d5e8582323158d8dh,0873ff457a2cd35d6h,0b3e951b994ad49ceh,0e454dd41a0aa1da2h
 dq 0b97ab2bdd1cacb1eh,0535bfa7adcbf3aach,0e09bc68b8ce5ca71h,0c0e71df965d1c942h,0d5c41bb1c26bce8ah,06e74179ee6207e40h,07e002bd1cc49ce19h,0b2fe7551273895a9h
 dq 015696e1ef66c1002h,01997334ae916fce5h,0ce4564b1078b5ac9h,0c25ad93ad96b9f34h,0cc7a25bdfc8ba8b0h,04ea5c56e30bc605bh,04698d2a247900bffh,0ccde3108b5b367dbh
 dq 0b489469de9ef6db2h,06b0b88aeca30e8c2h,0d52c85b8881e2ad2h,0f457734386a4668eh,06427354eda6fefach,0741cc2bbc0c67049h,0f56cd714ee3e3010h,07308feccaf1b6a2fh
 dq 0c661b23f46ec3849h,0abfb6cd079c1048eh,0a29ffe96f30cb695h,06a27d5938810ca9ch,073fe678fbb9dc2b8h,0607ecdd8e42e0d49h,00cc25d5db5d1afd3h,02aee5dff7483b97dh
 dq 0e0c83275a2dcf3d1h,0675d2baab6a947edh,010ddf8bd0f8dfb1fh,02aea647433de5fe8h,0d30fad8640772c5fh,053e89cd3524e5bdch,08f39fd2d414aa526h,085eaf91778ae1733h
 dq 0740796579d99335bh,0bdae203c2bffb846h,059827af294bd7cb4h,01c3bf54e6885764eh,0df428f0626a26e5fh,0aef76eee641e321bh,09ed2553dce5ecea9h,06d553bd3787ba450h
 dq 04a0d902b2daa1d8ah,0d2a6b3806c15f5e7h,0c647a32942c50887h,075ab91cbe791db23h,0a7aa50caaa41357dh,0cbbc86747c865d3fh,0ec916e57f3d8e8cbh,096c4b1f53d92d9b2h
 dq 0e10a997e2e386ea8h,09d5da82e5c45f82fh,03d11e571d8248c7eh,0880e423034e83011h,0879eaf6a77e8c2efh,0db9e1d69ec72ecf4h,0b616c1ff400561f3h,0826479ed716a4015h
 dq 0c38d5ae5018fb1c1h,0093bc31366329ca5h,0da96ec6f51fc5efch,003dc442f5d4bfbfch,000922f1929d7203fh,06d5e6986962e0000h,044be5f996dd69d7dh,0b934a63e4508e98bh
 dq 0b1b56f9c2746c449h,089c85d8d93e3669dh,00173754c58be9961h,05a909cca6e514bedh,0e3dcfc18071d5b71h,09d1af12aacbdeffah,039c51af3cc452b7fh,0600a658a2a7528a0h
 dq 04ac4aed826f4f08bh,015e72b9e7a227381h,049484c5ff5c75700h,0f7fb54f32e13485eh,08e99cf3f11fe6612h,05940b5d8b875be0dh,09b888711ae72432eh,03c34af2b85c11ca5h
 dq 04235c2c4dd7ba7bfh,003ae2847ffb3f6a4h,0fe4709047e45827bh,0fd738796a0c39a32h,0bec834c9f31afdb5h,065ea96df15c31609h,082024ff59c1ba1c5h,0bc6197e271970a08h
 dq 0cdf66270e2a9fa20h,097d3bee7c0e7dbabh,04d14729f3689e271h,016e055feb8f3b92dh,013c454b9880078bah,0a14d43d72554fdb2h,0a1f566ff51b88996h,016d32aefe2b561aah
 dq 034501dbbe3060772h,06df257979cabadf7h,013f7c130bc346b4dh,0fb4e1a5f39ec056eh,0d14f1e3550bcbc28h,00b4406190232279bh,0964627c8942025abh,02b164271e319e7f4h
 dq 0c114fc1e910960dah,006996c4c44f4f3e0h,0b21cac44531f4be3h,0198fa80863a46162h,007bf34f950bafd5bh,002416522197000ceh,01c0c4108bbc7c8eah,024bb54fb3b53c5a7h
 dq 0e0f622c54e38e647h,0550b1272c1b3bc96h,0e105ba75386b0e7eh,0013d67e073795f6bh,0dfac7645efa98b31h,00ce7788a095f9e8fh,0705abdbd144bec5bh,0a05f80829d6ce2d7h
 dq 01bf5926bf0c324b7h,02ecda789265b527eh,01f5a454b51bdd878h,060b7efb9a6c506e3h,0b5ce49b8d3d3a6fbh,07c8b8f2aea0284abh,036d0f06ec93344dfh,009d620f283322580h
 dq 01c77883f440bae68h,069188ad131b5d6bah,0c6274d0f0c10ce87h,06a5a7839f94cf418h,0a15c49b2f5c7555dh,041279d97060a6335h,06227239fdd5e6e31h,0381e6e5099e23d01h
 dq 08e2cc282fecb7434h,0224f84444e910180h,08d9d059ac3c757f8h,088bbd8d91a5765a0h,07589452b1b436bcbh,035086f2b245b89c0h,087d5118bac83c9e1h,04838a599a5532821h
 dq 0ebd9291da819d2c0h,0b611f30c246bf36dh,0a31e3ef661f53d26h,01f75f44a39430c73h,08fbf44cc006aca19h,068cded38dd86c0adh,01d63494a494a2a15h,0c62be8ddb1bee195h
 dq 0ea4e304a231517f5h,0d56c71840dfddca4h,0276eeb5a9c4ec027h,0b3541ab28fab3b6bh,088edccca14c94ed5h,024ac86c1cc9b95c2h,0ddc4fa26e43b44a6h,0ea644dd8e3d34750h
 dq 093c1288bf6ecd186h,023b57dfa0585e17eh,035996dca0d1e0fech,0f3d8ba785fb86226h,0d9b31a903667e09fh,0dcfe02c1c00086a5h,0788bf02c2e00da64h,099fb578adc480539h
 dq 07a1e6e9c59693a8eh,0d05bc2edf35d1f14h,081597bdce83d223ch,03042842ca43faf67h,0e9280f802e95e466h,0f1b808e87c49ca2bh,0d489cae25ea7bfa9h,0ca3509a07d8ea80eh
 dq 00fd00d8ac3b837beh,08eb55245f90edf92h,049a7c407f0da28e8h,0542e11c05fd9cf66h,08c292ced7f679952h,0971e2dafdf07dea0h,046509a174305b022h,0c5a1f17f6bb884bbh
 dq 0cc2ffaff59b26cb4h,0ca61eea8c1bd6689h,0926be995f22edeefh,0cdbf3ea553009f30h,083ce36d545ca95c8h,0421624019f12a651h,08ae56d639bfd2df9h,0638deb71464104d6h
 dq 014947d5c43b278beh,0ab3332440566615eh,0ea3e1478bca5c5f2h,0123a7d6b8f38abcfh,06bee137a83b0f981h,00e79fbca550c9efeh,0aa03c271f9028972h,0d2327ab5586b143dh
 dq 0b1b2f0ded047570fh,054623a176ef0e86ah,0ea83237320536004h,0699dfabd9f49e55eh,0a16ac3e2e8684fe3h,025dec915d1f4fcc5h,08e9c0d645cf5acbfh,0e6ac5037ae5139e0h
 dq 0161f1d28cadd66ebh,0f0504392973a4485h,0ff5768a203136fb4h,059ce66f6fc3da2e7h,005680edccb348d82h,06d22bbd2b0cd8ef3h,075d4c2c9d9e13301h,03b0d8243c54693d4h
 dq 00dbe658d48e20b7dh,0dd3ef3963815bd6fh,0842538e2154540fbh,07d96ca25a87086a1h,0203508465c325c0ch,0468e876c86e2d559h,0c55f3ed6593d085bh,04b978e5adfa0aed3h
 dq 014eb488eccdf6a8bh,0e40a0f14d49b12b3h,0d54f53bd4a0779ddh,08a9be05111cf22c3h,0b4cf7bfbef4cfc73h,0689e15087813d257h,02e13610f87605cffh,0baea828a65d57dceh
 dq 068a684a1d0d791f9h,008cfbb72c845078eh,02fece63725feabd3h,0271006e77ec23543h,080fc86b3d88a8597h,0a7bc59b313167ecah,0d5bcef4a9ff6b5fch,0be7791adfcb221c2h
 dq 08ad6cf8ea7fa5c9eh,0e3e3ad81c1bdc705h,0cf11d71fe0bf5c67h,0fd81918b8c4f0fd7h,08f88a4ec5305f16dh,082f9dd2c176f41feh,0b993198ed4010d64h,08747cde8562f98fah
 dq 0812f76342fa9efceh,09381ea71f8fb17e7h,0027e395acc7430adh,0bee65fa2d3dcd320h,073feeb75be172af6h,053637f30021cb494h,09d05eb4f98f98bbah,059f2b9eba4fc445bh
 dq 09d210689f1d7f00ah,04367fcce3e15b8dch,0616612943d24985fh,054075acf721f4a31h,004ddfdc4bd8340c7h,0c4c1d934e7437c21h,03c722d0731708132h,013d4f8d3a39b808dh
 dq 089493e26534ca50eh,02c88bb6547f56b09h,06f4863d293e72c26h,0af0bdd52fb31d260h,0508319a64f0f144fh,0b1d342e0fa0a765fh,0402aaf624dbcc65dh,03aef68d78656ac5ah
 dq 0aa32845ed22bc64ah,02b620ac953ae017fh,0dfca90962b743f15h,0ebe172a18948aa31h,0beaaa7a4b0444dc9h,0277b43a1327a1437h,08b56ae1a55ea5f22h,093dabd64877aaac4h
 dq 07681c71b440c4c0bh,04c4386743f8dfe28h,009bad818303e2bf8h,0b23c402d30fd4b05h,0ca9d062542f30e10h,0eb367df281c32bf0h,096f7c2c06fdaadd2h,08d91716fd5a6855ch
 dq 01f6f41ec50f47b93h,08a97326ac56154e9h,00f83b0ab46f5b790h,02fdd5b3266dc1b17h,022a497c95d0789cbh,057b967708f2b6589h,0ecdbc8ace8b12f06h,02f223b7a46c72a5eh
 dq 0576fc6fc6b1084f7h,087915be0ca70f7a7h,0237204a5cdb0a333h,00537bef19c65e0b3h,04f309c8075a43b30h,098d714a999cfcd48h,08c29248df29d1fcch,0a26b53c24b975dd0h
 dq 0b84bfbddd1999200h,090e70d26624ba471h,07a98c9490b6a139ch,0a0df9db0d9f25306h,0494a27695e7df5feh,04369a97e242b8317h,00ff699c5355e0400h,0491eaad76cfbad51h
 dq 096073c1c95ca208ch,072cff691aad3b42eh,02ab1ec4972e31c8eh,0dfe2317b3b3ebe46h,0ec6b3d922380c107h,0a05425ba7b8d51fdh,0f9a74ac4e646ca81h,071b19de8f4049138h
 dq 0d8261ff416bd0068h,047b02e4e4b74ac3ch,0218c9858d4882ab1h,04878665e68f5139fh,04d5a55b2448cbde1h,087bd95b52588c6b7h,0481b2ce9ac931328h,040cf974a3f4911a1h
 dq 0f4d6894e19ce3724h,0f61db5d2038b0223h,0a2256051ee20e12ch,051f99d83c057fc76h,06c16f8a6f34469f5h,08b26d89d32188e13h,00b818fe4246a96f0h,05441b92868b38920h
 dq 07a29103cf555b6cdh,09380289939ada91eh,00c30c58fc23d52edh,05b5ba3ee7b87e393h,062b56b74cfaf3704h,027630aee3ad7d4e8h,0c2020edc17376f4fh,016529b852ac0771eh
 dq 0774372a633d2dbb4h,095e05eab2d0bad98h,08269976d80c9819bh,0fe5b091411e67b13h,0e4791c40d94f5294h,0b3077a035ed0d359h,0b1da32247ba7e067h,0d0cc33da7d5b8374h
 dq 0ab73c6087e31428fh,0e772965779e8a0b3h,03b7faf8796d345ebh,09156219ff18407d9h,0ddc828fc0c11ea29h,0b1cf1c78c96939e9h,0ab86dc12d16df8ech,06a7ac67b04b8caach
 dq 057dd6f3e2722b8c2h,08a2bbdb462a04283h,0e51c5d6acd68593fh,0b2699a1a322ccce5h,0a7603a654d7a6531h,0ea2c73d81bca2b31h,03236895f4497462fh,0edc52e708877b67ah
 dq 06993490a1b69445ch,05dd0e94e699eaf6eh,028dc5fd888c31770h,09eab9ce60ddcd2c4h,0fddeb184e7b19838h,0000000b3d160372ah,0a600000000000000h,093a03bfaa3af4aa3h
 dq 0849d8c8e0abe7de6h,093cc3fdf990d20e3h,0dda9b6e3e2098b12h,01f1f428840940a71h,02eac03887ed7b195h,0d1837ac5a310c3efh,06d49b370649ed7bah,01cce3f951a03b231h
 dq 0f16eb5495bd4252eh,07d767a6bd9059ff9h,0518fef05994ec300h,0ff74fd85b106c4c1h,0d2aa67ab20003922h,0fec9d69da0606b80h,0d1c7ceadfb51264ch,0ff3ac5d8b6ab46cfh
 dq 07d59dff521c24501h,040449347caead8aeh,0e35c4fb3d55a1da0h,01daadb9cec4e7ecch,08e234bbe06c9c85fh,00913f709412c0816h,0332eefcb6e8fa483h,04b0280eed4799150h
 dq 0daf6c5336fc4acf3h,0ba183f1be11c6520h,05b4926cbfd044f82h,07bde71073bb0a5aah,055a07a454e7cfc68h,0a8f364b6d5f8dcb7h,0ea3dbc654e2c6ce2h,03fa3ee7bd0ddf73eh
 dq 0047f3b173d9c1e3ch,0b9ca841c81bca453h,00504eb4e85b22a84h,0f4e1db38dbc49d39h,07469a836a69219afh,0bc20fe79eeddb7c0h,026fcba5973f7b014h,049105ac83d508967h
 dq 0f1459c69993275e3h,093adafa66b7ee334h,098e509fe8fa3f03bh,0336864a590a1dc13h,0904bc9792ad98d68h,060f38feb09bf2ad0h,0173f27a94a755a54h,0e9c919495e63c572h
 dq 0f42eabeae22c7001h,0d5418d65395c2897h,0bcdc19c113d28749h,0efa4f1e4544bae81h,0e5ce4dcc626cc986h,0ab8b8150d3c7e52fh,01d3589309fc4236eh,0bf74d619e95256e9h
 dq 0b9190a0eadd2ba7ch,0377db2501a1baa90h,0f125fdc294e0657dh,050a974b763ff905eh,0955592e07fe3e52dh,00691b880dcf2d89bh,065171b910c1dd3cfh,0f8c65b29d07d825ch
 dq 095caa77716cc9ccch,03f39f13260e3188eh,0f01c1c07393be4bdh,0a064baf986511d0eh,0ad67c1d1ab4b89f8h,07d603d25679e03afh,03fba41197007f067h,00a39bea918b7c424h
 dq 097d40a368e7d7189h,061cb828a0cca7626h,08fedf6e41a2edf4bh,0fa2f78a02b04477fh,04eb5f91302393b0ch,0aa4d9f20582c1db9h,04d4b6427bd616fbeh,00a570369dc107a55h
 dq 0d0de9d62f7d46bfeh,0956be5129b66ab03h,08e86deadb9fd3e46h,096e5888347304a7bh,03534da10d2573aa7h,0755b78a949278e76h,044e5babafb9d2833h,059240f77da63be51h
 dq 0aa1ace4d8d2d1000h,066cff8a91eda54d2h,0834310f3ffac4591h,0bb89ef6e9f80ca3ah,0bbc95bce11a5c91ch,08c072d6b72c24a5eh,0a554d29a35d9fa40h,0445e0b7fd9ae65c2h
 dq 0ca6a11ad6470b3c5h,0b078fc563603a368h,013234536553257d6h,0ab136cfeeed4f666h,0b048e9b4fa9e3c5ch,06e42de9e7bd67767h,01fa8a747c361805eh,027f9cb0677b263f4h
 dq 0050210bad1d36051h,02b4ee9f7ede6d73fh,0dfbc63cb0f0d8ff9h,0fd246a3e76ee93b1h,0dfa41f842c9dee39h,00ae160b95b955dddh,0039eb141ee380183h,0f8e8dba5f6539b25h
 dq 0e5124d58fe242821h,0a30d0534beab63dfh,086937908ef208481h,067bc60e093b42900h,0bea63c334f5a8705h,0bd13da5c09c66e28h,0903e416f2dbbecf8h,025088fab6e004f76h
 dq 04c7a29a24103653eh,055452f6a1f23b3ach,087d9bdcbaeb42642h,045085eda458a6cech,0773f89d6f88d2a21h,0d3e94cc0126529d4h,0f3ab9075620fb3d5h,0c8fe719198b64d12h
 dq 07f5b582001a4f9fdh,0ab129211f82098d5h,0e4558a441c64f4b1h,03f89c7dd8196233bh,0a3e8c6563e34a628h,0c18ffc0f80ae3938h,0f1b644ee2de456d5h,0c4097967309a2b79h
 dq 0f7394571a23bb530h,0bbee70e8ab83f665h,087e766c8621fe84ch,05c8f2a50f00008a2h,06da2706888a22048h,0fefb6fa445c19f65h,03058119a8cc26829h,05dd14edae83f3d28h
 dq 003bc553f1f171e79h,0628aafe31f27d532h,06f066614420cf8eeh,0dab441d247ef01a5h,05f3169b28651f6ech,0f4df800362783357h,0917c3d17f50f95a5h,0212e656c0bb443f9h
 dq 0ad3ea4fefa20715ch,05a601c6a6370f196h,0d6ed410e5db48ba9h,03453c85ebdb1b4adh,0af20324c51d4ac7fh,087dc6b24c3c54d0dh,0dc3bb5e5910d2e10h,0fe4df852702eead8h
 dq 02dac059ed9d29f6fh,0fa095d975b15ce93h,0fe0b55c64dcbf7e1h,0abac98a287ff20d1h,066ea76812e9312f1h,02de73eb180b0a86eh,0c6a8994b6aaaf1b5h,07d11cf46df0c4b91h
 dq 001dc6cba035709f7h,0405ddedba4e68511h,07912f7d3487123cfh,07f247f8502e219e8h,0ffd441ba6e1402c9h,0d5640e4f6387a387h,0b44eb79d8d6206e4h,000b6659f7c0f3573h
 dq 0fdd30cc3863c6098h,07143f465b8696c2fh,04785c1cf0e377133h,09e3414105c4187d9h,04fb6698e71e2f6ddh,09ac8db989d390d32h,032acf6c258edcfe1h,005bf4d381d7b5f2dh
 dq 0724a26656dafd029h,003759489527324c3h,086ab6c40c7708047h,0d3bcef0c39fc562ah,091453923cb381fceh,035eb98fc1ecc05f3h,079c1f49427c67645h,0edfc61abd6479483h
 dq 0ab59862476e409f7h,08ef7cacb1a4c82d6h,05956dafde97e7514h,06c92789a475de36bh,02129f40a549dc4fbh,03a3b0741e07e2111h,0382e0138360c754ah,09f8793c054340791h
 dq 04098c9cb280110d1h,0ab2bf02167761613h,0beb84ac4fd52089dh,03c715c0a49741112h,07beae521386132e3h,096b1f92f0b74435ah,0653f56ab8f4fcbaah,0457ae8ca24ec92beh
 dq 02d263e58a2a5f8f5h,070d8263272c1cf4fh,000000000000000f3h,0f78c759624000000h,06ed559c4aac1efeah,002cbcf60acc64fffh,07abc65fc99a923dch,089399745a99c7926h
 dq 00930347550bc01a6h,0716670f9de35951dh,0d958ecec83b133bdh,082e54b7c0dcbe3deh,0fffdbd19a70b8096h,04a1168cfae9b5748h,0ba5f6737b9a79f1bh,0a696ea6100071a02h
 dq 0e12c5a4e684a417ah,0bcb006c751f40672h,0025c7d0a7c24027fh,0e28fad5f8a2c0048h,0dd02c94463708326h,0b5cd1ef4a74195fch,09fb9a035f970fb30h,0e319e602e4901edbh
 dq 082a9b027d1cb7049h,0871d3942e7dcb542h,0cb52feadef411b70h,0a18b091a2b4c3f2fh,0a952b0218a30a75fh,063e4472ad9077beah,0b57180d9391a875bh,0fc5205a6c955dc96h
 dq 04bed5711edb09caeh,0962a6ae5aa173caeh,02c96282b2f04a48bh,0b909bb2cdc89ce09h,0b6e6ecaff251af59h,08c3b9e6c3bdd73f1h,0f3fa2932422753ffh,064894b03f4eb8aaeh
 dq 08286454304374f7fh,09244b58c334e8a29h,0bbf23efea2234d3bh,05addcc8ca408e312h,088ccbdea7c5a6817h,07759c7821640ada4h,056bb7d8495040fd0h,0749abda243afdeeeh
 dq 0a01c218d21ebe054h,0c86285f61590a936h,00c1aa5e9ae3e044dh,0eb5fa4f5ee4fa0eah,0675c162a403d8862h,0936b4e1fb4abfad0h,00c1d39300b0db963h,063daca52a050ceb8h
 dq 0436f57313509f86ah,01768eeda78071715h,013934957ad7ae594h,0cbe978d10225aa73h,0a904ec312070c46bh,0b5cc4ea0c023f47ah,06c1401e3af20ed43h,0d8be4d6537912094h
 dq 06b3107fbc3ec3e58h,0da32b87989927956h,0d96b0dd73793c42ch,09e2d26ac1486fbb1h,01f8e19133e24c5bah,0b07929196f222e22h,0bb549421a7085b1ch,0b75d0a80285262c6h
 dq 0ea86991c387856f3h,0018ed1ae4f9bc666h,021ea08d9d2473ae5h,02f9de041e6a5ab58h,08ea7bcbfa1d3229dh,0c2c610789165de86h,0b474a05eec9fcc7fh,068aac3b8b1ff7270h
 dq 03ad4b25456ad887dh,085e5366e33e4f69dh,09f71cd404e46783eh,00bbd3491418768fdh,0a275a72a766e2dc6h,09d3ee2cd9226c389h,0891edc956c56dda8h,024b76d3b94c8ccd3h
 dq 04eec979617e1aef6h,0e75db040740e126ch,0eb16db8e861d9d01h,0ec88fb55b3ab0b6fh,0a3c93d0fa37f8d2fh,00fea2418ba1f693ch,08eb0491f42eb658eh,01fc14eb90fae93bfh
 dq 0b07e83b2f3d422e8h,092ee6a34b3c497e5h,00302f609aea69720h,0557820a4a5c2b927h,0e6543da859fc4684h,040cce3993d5b17dbh,00f9d9f80d78948a9h,024bbeb4560daea99h
 dq 05b73eb0ad382fd52h,0c8806ebc2c4d631bh,048602de1e9732f4dh,018a91bd797c972d8h,0177530f368dcc9bbh,0112c49f31e5e89aah,01026c62cb105a7a3h,0e487b4f9b66d8642h
 dq 0facb9dcdab78da67h,01169507fa39acb01h,0f65ffc8b3505b176h,072915ccff9cc9968h,0eeaa92d6038fd48fh,0308e582e12b94928h,0df140bd1936940b6h,0a8a6986864957a15h
 dq 013955f6ec15ce8e0h,0e3b16a6e7e14b2f1h,06ed70b347beebcddh,0bf2940fcc25d6370h,09014af22c47c0b0fh,08dd5c56f143bd4d6h,0b868e1eabe4bec08h,0fea3166a8d1b8a37h
 dq 013a5bb8a7dde089eh,0c01b1cb094432c41h,0dff2e91927bf7aa3h,0d48b24577ae79a4dh,0f87613ce5407d419h,04d5ddb4c67810087h,0a5d4abcfa166650bh,08cc2e8fc5cf01044h
 dq 09941dd85e013fd04h,03755436a1cb13cc7h,007b63b64bac8413fh,014760c2f24316fdah,07e9f3c2604e066ebh,07ae2b0e5fb7ccfc3h,020a421a2c1f8db9dh,064142b709739a887h
 dq 07357cf015096bfcbh,00c9b847c1d3add64h,063547737d37c98c3h,03d6f0d7729fe5073h,048ca7fa795ddbfa8h,0ad8f68c6fe86b912h,0bf91844ddfe52598h,0eda0f0730cc6fb7dh
 dq 074508184ecc2d9c0h,0d67ce2038cf11c0dh,0c7f313b9d3a8b56eh,05505294376dfc6e7h,0104eb612af462e53h,042f2a0754ffa743bh,0b53459faff3b9675h,0b68dbd488cafe6a4h
 dq 0126c8ccaa07b2cc6h,0d63d686494746c95h,041f41505ac94faeah,05d8950c766e95222h,0290355f5725b9c15h,0cbf0dbb765dce4b9h,060be6a981745fe62h,08d3c433a2affcacbh
 dq 0aaab76a67cd1e6beh,0a7950d6ccf590fabh,066f04bcd5ff73c8eh,08f1b6013ab8f2be0h,0da2b61fa05c3a593h,034cedf1907e38a3ch,0c1bc798635f20c64h,01d63f4f51aef0e21h
 dq 0911c8d300fca27a9h,09f0db2230299ee2eh,01ffb143809c13541h,0ae180110c3b19cf8h,067e54d43d141b19fh,0a14c72b8308f89afh,049aae5a6bf481c59h,0644c5267bc155f31h
 dq 0ce039c9270bde486h,0cf57b27af819fe97h,0846a3a03b7d1bd26h,062a9c3f886e3cb45h,036ad6888dc8b5d40h,0e3bfd29ed3fa186eh,0198d2faa33b65612h,013ad5213312f29fdh
 dq 0d7c3481e011b4128h,07c2770bd1cdaec9fh,0d4d4a33182646987h,063ae1da1cda8438fh,05585c2cb47586b73h,0e31f1c1cfa56093eh,0b4f86318bc74641fh,0251b1d56dae501bah
 dq 03b50bd9ddc1988d8h,079d4503ee6d2e8b5h,00000000000000000h,0aed0e24731b32106h,0bbb71035e36df259h,0df46fcbcd30437feh,0c6f5bb78e1e7fc0bh,015a4bfa7227749c0h
 dq 07eeb756101fa1e8ah,02394a4e343f4e6c1h,07db426a925e83f59h,03aa7ac1e24930e94h,077b1ccd45e91de88h,068f066e79658c970h,05375ee4bf6693b4ah,09c572910a2c78a78h
 dq 0ae55cfa109152160h,04d52830324416522h,068dd4d434e33947bh,00acf1c3276bde1e0h,0e73999ac798f2a64h,09def4cd7d110ec2ch,09cc6763dd0908364h,0837c9215ae907e0dh
 dq 0721ded7953b3c484h,07e932a68b4ae45d5h,02e36a486b557a22ah,096380b560cf4e1cch,0e3c4a1690b761da2h,0a45f271748675ecch,0388632ab1086c001h,09b49cff7d177fa77h
 dq 0bb43c38ef83e286ah,0f920b07e16fc01e6h,0ed46d02e49573134h,0549b4e705965d690h,026cedecc82084782h,04e281f19bff6f9efh,04d2f2501c6ab1febh,0f86455f268731c69h
 dq 08d667d9d11165d52h,075c81839540861f3h,0b9bda193ad89543fh,04518b3c761cc9224h,02e5e99d773dc70ddh,0d205375df276e8f1h,087c76d7e83479571h,0afe4015074cd36a4h
 dq 01d4907dca30e028eh,04910ca39845bf496h,0893cf199e9ba6e09h,0af6580f46d043033h,0d3aa24f6edafd9a3h,055e9f6b556def0e2h,017fdb27f1db30d33h,0d6c7124ae71b5b86h
 dq 0c3b536ecb5c51374h,02abd6115e52bb81ch,0641a48e4e7d19531h,02a7b7a40b1c53d38h,0f713635d00889ca7h,04bfa9f0b4f1c7142h,0c71d2983328beb7fh,093aadd4dda4d187dh
 dq 01c6d6a2150259647h,00735116ed3f5f13ch,09d006150acb41130h,09bfea190345472d4h,018f6c7f1aed89ffdh,0326bced085954ae7h,086db41828aeb8995h,0ad28ad42864c6046h
 dq 027084c637483d05bh,00599289b572475eah,0cd724bf973259f4ah,0414ea35c8918ef10h,0cb81ad6ce48090bch,05b7ee6bee7664874h,0fb800b4df7a7c881h,09be0fea88a35af28h
 dq 06ab5eeefb5f1c930h,0ee0b0edb18e62a82h,0e4a8d847000ac93fh,0e915f3e675a50949h,019444def833cec92h,086d5622d4edcf3c8h,0eb403b3e43983978h,0d83c0b5d3fac374eh
 dq 0469058fabec34a86h,0bb97c77306e412e7h,0b52a19a452cb489dh,0a03f3b20f3664bbch,0f87c9a9f945b25edh,09baffe88684cb192h,0abb53ec7f69416eah,0a5cd4b7d04871665h
 dq 0312a8ecd93cc1996h,0be85f05ac896e081h,02cbe7df56a5001a4h,0a00bdc7789e9a8c3h,0b5fb663c5cb210c3h,02e3d5f337001462bh,008ca35f323e9bd81h,01f386d2ac6ea6553h
 dq 0007011f865a2f3feh,05f89591f2136c42ah,05c2cf2671a3befd0h,07162784244b4063bh,02eeba29bf89e5530h,0481873c204ab6142h,01e0f1da56649fec4h,02728e0c90c7688edh
 dq 0ae3ff7b6401ead35h,05d47ae00f76b3423h,0da3c2b06ea5baa2bh,05eaa451e83c6549bh,0771b0e5602743e9dh,01e6c7043bfd2df53h,0300784a2c3d1ef6ah,0d1a9d81131712038h
 dq 0d2335d7d4c18aa9dh,0a728b81ac98e2325h,061319bb31bc713e9h,0f3d9c89cf81c585dh,0c9fb4c59598c6163h,050d29a54006f1ea2h,00edc1dbb6743fb6fh,0c52e5f1c40e1aa61h
 dq 0f800bfae5a1a34c7h,0fcf1ffbf52085a62h,0c946048007d97a9dh,0a274b85c6c60c647h,0f6f8ff2fe118fe7ch,0d840c864294aaecch,0b6dceb0f8c6fbfa2h,0d28837a7472738f0h
 dq 0fb0620aeb247bf2fh,0689769fda6bd244fh,0098cbb6678d88e79h,0b2a9ac7225ba7023h,02958a47e047f02f2h,0d0cbd65c79dc2257h,0baa4adfd89b54f71h,080e6e56305955244h
 dq 09049de615ae68973h,0b9a778c8390b26c3h,0b422d1b22ad6d36ch,01210747f30320d41h,095ef3e7c8c510f1eh,0a89d20590f4e7b79h,00ff133f11fe3e916h,083b693a04026dfa0h
 dq 018be26565cbe1773h,0da9822f862731f8bh,0f1ceea80f907c154h,054550584eb2b512ch,09dda5ed0aba093a3h,09c6e87e78e01b89bh,0c192ff91776ed026h,009c46e673918cfa4h
 dq 03a425d3194a13500h,0f3779dc58317fbfah,045f542c9cc6125f6h,05cd6a77adb26dd3bh,002369bd390d6e0c0h,0f6498b1d128dca5ch,0be0a90044968a665h,0a439b35b3a61dd4ah
 dq 01dd1a7533e36b21ch,07b13c69a19f3e3d8h,0cc6b6436d9b0f0dah,02763285d857c4c71h,0e51255d4de8b6e52h,099cc637708edd7b7h,04b5f5a43750f0e7fh,01df9ccf778c98f46h
 dq 0b77a9a0cbcc06beeh,070657d9d41f85871h,09b1c01e1d2699a30h,04e5c89e8260d4e65h,01b84471057611b43h,00896fd112a8a9449h,07b7228367087f04fh,0133fd0dcf62d4481h
 dq 05f51b2f34bc670a0h,0cf6c312d03fe45dfh,02aa80580464cd1eah,03cc1e8819a66c1c2h,056571fb7ed2b256fh,01510787a0f7091fdh,024a1b2672cd7700ch,0faf4888e5358d489h
 dq 0d59599b280cdb4deh,0d4bec7130e5e327bh,0000000ff45acc736h,04d64000000000000h,0e75f750b3bf8afe2h,0ea6cccce04ef0722h,050ac50d5c94d83a4h,0f80ac0d7dc6c62fch
 dq 0fce6c3f60fcad5eeh,0cc828a6d0a4c1741h,06edee9a960d5e269h,0c0dbb7e5685c2a56h,07291c4afc20d5667h,05817336980c7cc03h,05efe26edd6f969efh,051687a2f9fee993dh
 dq 0c786218af624be7fh,09875d9873f092fabh,0543c42bd34e78639h,08c83c38191dda808h,05eb717fe7b01b79dh,04a8de6759ae9be25h,0d203d91ff55db457h,004afa847e9614dd0h
 dq 024112d38054f2580h,090341aff4fc1d99ch,0691ec3fac58170d6h,0931fe133480447bbh,0a32d9fd12533a184h,07c9d41e21700705ch,0a4510d8a693f9021h,0ae17c7a2925c1fd8h
 dq 0ba9727b1d3583e53h,00b789133ec90c8afh,00d8e640696474f33h,0c6457cae7f5dbc3eh,01c6e276f7331d89ah,0bd7ba620a7e5c62eh,0e48e42a1e12dd9f0h,0265eb182e19fa65fh
 dq 0f58809b507847e18h,03569a247bd6ba03bh,01ebce42c6114f21ch,0b8035d976afad97bh,0d59f02bcb5db5f6ch,032ca6e9cf4b4c175h,0f1517f6120d08ddeh,0ebf7e2594d80d649h
 dq 0b0bd6187c73ce3dbh,0711cf18130115285h,0bd116f4ecf16fb8eh,07267984417c28c33h,0b35e83b94f10cd77h,04b33edce59ae6e4ch,0a8e2aa5fc7be4ef9h,0b519acccc000f14ah
 dq 0d8aea52e7442b8d5h,0b1df9c11bdf119c5h,0e5f39af716906c64h,0d9dd7e03b1e09a71h,0b9e1bd5e490dcb63h,0e83709d7e324eab3h,025f27454b846e93bh,0bdbcc768f359ad02h
 dq 0a7996f50253ea121h,0ade3463685e5516fh,024768c3edd41d29ch,034ffcb21004431cdh,0193c895e62748f6bh,0ba07d9c0e0af8aa9h,0dede7be5a77e213fh,0df28e9811fc8d714h
 dq 03467bca59515e01eh,03b105f536d9babd5h,0ed88e3e474ca33ceh,0172a1240a2524065h,0dddab263f29e733bh,025388555967a2063h,0ed881cb350418466h,001a960bd4e7fa055h
 dq 0f3e15b7259997b2ah,00fce8187a125ba2ah,0355bdd6bf69c51e6h,0fd639a4a0b9ed2eeh,0b0e84fdc1f218cedh,04ed250ea650744c1h,09f16dbadc3fdeb24h,014291aa4ef130bbfh
 dq 06de802cec517baaeh,0890d7593d2627d20h,0c066178a91fe238dh,027723a322fb9ee08h,0daa8bddddce941a8h,028abd4fe44e209f6h,0a9a3fa3f80ca808dh,0ed29814a7e599cb9h
 dq 09124c1984e0f12c6h,0bbedc7833bbda083h,014c365bf64c6cb72h,0eba9c53d1510761dh,0e6ec8b64a50bc8bbh,05c4c9f4065b77306h,0f472d3a81167c34dh,00e94fee130d971cah
 dq 072f0e00c2432e99dh,02abe901e00bcce09h,085a2162e8ca9f49dh,01eb8847fd227abd6h,08f9e4a2e9c6aecddh,0890a319e35838ff4h,0ffe55fd78a8c5bb6h,06423a9942573f71fh
 dq 015d4215c6bb04b69h,016568d961a9c7fa1h,0e044b376dc8bb5deh,0dab9b8320b02648dh,00d9e58f95911d7e6h,0a72d7d94bacee68dh,01c74b7e713df012ch,0022b683052e0b512h
 dq 0218ed6b2cdb668d3h,0e701d441bce277aeh,0880d8adab9907285h,096b10060be8d61a6h,003487e846495d995h,0f78f463c01366676h,06505dceb266833aeh,06207a86466cba2a8h
 dq 0efd166b8523e4f81h,0380770d08af83c9ah,0974fb121febd7089h,0306e785dbe923882h,0fbdab8ca6d945ef5h,09323fa07fa773be4h,030b30d732635f273h,01b4726266988086ch
 dq 0a4b17be099c6c9d0h,041a0a3c97556d6cch,07d1a41823a36093dh,03ced1c1177dec2a7h,05ed4481e1cc7feech,037a34801f048c0c2h,09c781a7b03281d81h,0e695732af61cbba3h
 dq 0639b439b27ce9a68h,0d3aa8b49b39cbeb8h,0c5dbf079a9c09e8eh,0838e7cf1732a6ae6h,0a71bf24ec4783e78h,06d248115a5852646h,098431ad67fb277c0h,06f87fa16c9bea34ah
 dq 0ddd21d6b0aec933bh,006786fc38968aff1h,0fc58dd770465e5b7h,0dfe8b9775902e617h,03e4db9a882e9a7f4h,0feb4696b4247f540h,0fd2f8f026bb84e87h,0ce5d2961ee1950e0h
 dq 0481dcf647af9370ch,0d14d5634c375ebd5h,03b793203bc49803ah,0b4359b855b3e353dh,0b1c12ce004b782f2h,0ea3b967e9f7eb7ebh,0b9562fa9f5fdfb16h,08ae328291f352529h
 dq 04d4698136c4d6e3ah,09c7a5341029c254ah,04f585e7170f9b56dh,0f89ac783a88fc5b0h,03e0986fb21080e7ah,08e650e78f77ed8fah,0a6d8cdb905ae94edh,085c248b33d13e76dh
 dq 07bca43f8dc0f97e3h,0996b6ee13c6b1157h,0b6f12dd082d18853h,0ca6129a5e17a569fh,050641a4f84b77e79h,0747a8c57f947203dh,09d98b172749c12a4h,0eb6dbedce7c8d4adh
 dq 0e4f379fdad94ecc3h,0c75b8a437d2a7405h,0ce1a12cd86d5da88h,07906d7771438d394h,07913ea5986c246cah,0e6095297c0108d0fh,000b7a771b141d0f7h,01800000000000000h
 dq 056f7f1db8b14b6f4h,00731a179e8102642h,04b46ebb57587e550h,09982f1607cf25e48h,029f6a6379bc64582h,052e896f202f4e69ch,07db45f0d142cdcb9h,0aa2fb0678c3f669eh
 dq 0549e17d07035dfd5h,028306f63fcfdbff2h,07676c5c0ae0bdaf1h,0016d5d422fa29806h,06510697e307bff6eh,0e38802700297ac5bh,0788a84d08ae0d7f5h,0a9fb2ac8a10003ach
 dq 0d3643a97d432f060h,0312374499cf7540bh,00a0bde77fc8d59a9h,03ae03699146ce349h,0c0fed5c5c793a3ebh,017a189062576f36eh,0501ce1b11cf53dech,05dc43806763d1cd7h
 dq 0148847f06e1dbac5h,00e54d8431d6a4f95h,051c0b070bee5e133h,050852fb9485357bah,045e9a15a6a2801c0h,0de32d6a1bf8eb4aah,0151e7269e50e9c2bh,0e4541606499ae8c3h
 dq 0715a86e78560359dh,09bf2cae4e3fea66dh,04865bb21599d32d7h,0d276279c1f4adf19h,07d7ca0afcdf21423h,04ee282ce62d5be55h,05f6c7870ea2e5aadh,01f744b64ce7ee21eh
 dq 07357273178cca304h,066f93ffda02b5ecdh,030d8503b54c408c2h,09913152df7038a80h,0b173889deda3edd2h,0ede6b4bf87a7ba17h,02177dea93f9c34dfh,01d385dc7de0aff0dh
 dq 030be221998c24a6dh,06a1d5d1c0f32a4f7h,0a970648a79731fedh,08d7a0d1e37b71c0eh,0c34d26c91d972ec1h,02a291377df17c816h,0eeaabfc1b69f0a5bh,0bb158608b149696bh
 dq 038e38b1cfcfe9ef3h,04e229bf5019ba731h,02c2fc8ecec885b1eh,035a8b62bec118edah,0a13094801cb1cd08h,0c6ddee715a4d62b0h,022c814159ae53ee8h,04dae8b088681db8fh
 dq 068a7dd936c52c546h,0757a50506002d56bh,0bffea041f644df00h,017d7b6280e5a6c07h,0a99e3b8a6712d1d0h,07eb03e84703c2d5ch,0151d6455d2f5ce2eh,0f577f84876c2f1cdh
 dq 04edee3ff1125a466h,0aee6a345c643c361h,063699f0e2284a5dbh,0424b7d08c4f9196fh,09b467d1e0f41858dh,0aefd034e6f58765ch,04287f5f2df73eb6fh,09e10331cee3c1d3fh
 dq 0615fc359df8e403fh,0fa206cd5d24ad85fh,0f0275c1dbc493b1fh,0e4cb0b6fc9e0f33fh,0e4ff1653c32e698eh,04fd02bf89d752203h,0daa54b25341d5d5eh,064f1a82c25d344c6h
 dq 06feef57ac02915e9h,0bdc7b629b01cb19fh,018e0a91e5e82570eh,0952662bf1ea085d3h,03b7b74d852debb55h,0d88f9bb205ff7479h,06b0940c7f5a772d4h,0731f49ba4ab69028h
 dq 0e14a2ea64c6682cch,04298ec168f1dd888h,039a5b12f48fe433bh,09f20b01b8da7f7c5h,07fff0b185f896a58h,01e1bede28a33a1ech,0b14c2a0586ee5b39h,0867cf06fffeff286h
 dq 0dceac8058cf327aeh,06dc7819f6a2dbcabh,0c0c862aa7465d4a3h,0d6954ef561ae7866h,09d5fd93b413a8eb0h,03875bdf485a6913bh,086735b2f2f1d325ch,065aaa7d0d7437550h
 dq 0f197ffa5f3ec3861h,04c165d4ef9b3126dh,05e65a9fa84923e13h,0d0a03e083629321eh,0f7a44ed3cb8f5f75h,00504f3387fb2e38ch,093fce8b9e2e4557bh,0c4ec2a518c3584afh
 dq 0316c5ea4c992c900h,06c33e9953f7c11a2h,01e08bfce42299770h,03c03719194f2ede5h,010df4797a477a697h,06ccdc8a78becbdbch,0969a3fda825ef0dch,0a19e84f67356d317h
 dq 0cc8e4bc5209f3022h,00782fca66eb7473ch,094d942e15c1e09b0h,0ed4bf8d736a6c008h,01916f2d07c47756bh,01cfd6e0e74dafb95h,05428f302621e4753h,01204264df941a6ddh
 dq 075adb624dcd81437h,0b57b7bea61da6221h,0f6e8d588a509c40eh,0a581f2ef20a0b075h,01dee3701967525f8h,0cbcd01fac12bcefah,0f8370d801e8d1a5ch,0fb0b435d52dd5f5eh
 dq 047ed48edbaa4d388h,06048514b59baf8cbh,09f755dc0098b8b1ah,0679371779cf52625h,08ea7774b9826289dh,032ab2cb023db6d22h,0a1f0999d2b40d5cfh,04c8542017653b02fh
 dq 0a736ee633a1471ach,0eecba6708678f0b6h,0ac44d0ead46dd463h,0de9a5c9c6111d0a6h,0e8763dad48fa9c1fh,0247968cee082608ah,0822a48f53371b884h,035124f674c0979a1h
 dq 0015ddf3548f08dcah,0a19e591d725f3647h,00f6f9c62f4c47f25h,0cdd0e044e3167d31h,041323f6b9e21b386h,08e0b9dad5b194323h,06dac4bbef65816d6h,0e8d09704ab2d2028h
 dq 0f9714bac3c8af282h,0741325fa1c8489bch,0135cba0dfe1829dah,067cfeeb3b9b4f77fh,0de824f30464bfcffh,0ced92ee31343fde8h,099db7fbdef8229bbh,0c4e13fde2ed50877h
 dq 000000950d40e445ch,00c8b000000000000h,0bd2fad4b400fc676h,056391c84955976a2h,0a01ba795a91a5ddfh,06ba8a1f74224d2a6h,0f8f683cfa2b9dae1h,0342f6fcfd3a7e6bfh
 dq 0f1be5d2e13c296d6h,08ac6ff54a4f68c55h,06a28b0feed2839ceh,0f734988315701f47h,063f788a0138aa92ch,06780444ef0112124h,02d73991a30701475h,0dfbd731a771b5cc5h
 dq 0117e9ba440d6f58fh,0726e6be5ed8f4324h,0b39815d6ddd5446dh,018fdcfbf256c00f1h,0c40bc3d71f8f84beh,0001c13a451164c2ah,094002993bc428ba8h,0128a4a57458f3388h
 dq 0ef26a096e4ef5be0h,0cd00a42f354dba36h,041406db1b1b06e68h,0971ec69ca98ef952h,0ba0382968c88985eh,01b2e33dcc1e996e4h,0ed2e96d2d2cf797ah,03e82d119487795c7h
 dq 0d7fbb8a520715ca7h,01f8d525d1303d256h,0de94a152922417fdh,0b26c5e79322de1f6h,08c210ffc6143df81h,0f5e7d062c7e79059h,09a95fcf772a7ff5eh,0666fb032111bb672h
 dq 0c8f4d3c7bce00d27h,03f24572f9d6e0951h,02e0e5124534948d0h,023371eaf2434300bh,0ea218f14e3df749dh,0bd59091521ee691ch,0a801df24da82b5f6h,0985ce603e39e5727h
 dq 0661095fdb34694c2h,049b0eb6a5ee894e9h,0ac60dce8ec925849h,0278096c447c54478h,0d3c9a02c658c9235h,024eb216bed267bb1h,07084034738b19e99h,079b108f9bd70c0e8h
 dq 03882b19daf18e2a4h,06ca591475791d507h,0257127afae05732ch,0408b20bec5775953h,0fc048cfa04edfda2h,0303637a10bfcb947h,0acc88ab292ffab65h,0cf7c47615d778d31h
 dq 094eda6b5dda50de0h,0be879e8f7210d34ah,00142f22d5dbe4295h,0fe8ab912ae3aa411h,023397d92574c8289h,0a1579f903ec286ddh,014716f85ffd11bafh,01561e3bb65392e98h
 dq 0258ce140cb645d2eh,0c96791123b93017fh,0084ff1e297274e79h,0cd0894662db9dedfh,01273af1feeddee00h,01fa26daf353c9411h,0e4580b1c2d705aedh,0d7b4000fbad8cfa7h
 dq 0060c86777caf3306h,08f2c41425ec9e4a9h,09fdae05f0fc5f909h,05cf98638172c1916h,00cf4eb1958a4dd67h,0aa94b25a93a48b80h,02f8d3e8223a73513h,0e6f0e7585cb0ede2h
 dq 0cd63c44e323ac1a2h,0be19a7fec8262608h,0dcf81708d89b14f0h,09d750b3fac95e758h,0c6e355ac504f9953h,00754209f441895aeh,036a23f6e59ae39f4h,09878a315754bf6beh
 dq 0a8e5f9a539c96617h,0451acd9673aa9692h,06432b93ba7c63ebdh,080d0ab7c4021ad28h,0d31b2b236b9c9dafh,078684c34bd3eca3dh,043a13a00d1c09a71h,00057d2bae608da0dh
 dq 06f8aa08fd1928f9ah,058f443ba32c119a9h,0b156a61e4bdd3d7fh,07226e83c5b5c8f8eh,07991dd576dbc06e4h,0840fa8ffd07df8bdh,05a9b6fe65b091d17h,02610ee6f91883c2ch
 dq 024fc8cba7a2ea470h,0b2bec9eb12defd2eh,0ebfdb51191aa356fh,042611d51bc40f7c4h,080e38d0004da352dh,04fb7b9c05232f8e5h,0b2896d2420608953h,0d06a6ba3f78eadf9h
 dq 0431784184d46c30dh,0f66d6b0a5f7d31efh,038ee58215c3604edh,03daeb10130c2bbb8h,0ae6a168f8dab7338h,08245ad6b25c1b069h,0c9a10d17f769de4eh,02be230f02e67f0c3h
 dq 05a12e98469090e28h,081252a628d9eba68h,0fbc2fe8fe9b53515h,08b1eb598331b6a60h,022d6019716a0d09fh,0b97ab9a9f0cac219h,078e6d561a8f8f9d0h,0100579a82d5354edh
 dq 0047203e53b257490h,0f8a9ee44b222bb91h,03fadaa9f11f94502h,0037ab9b35420d4a6h,00aaf6c782e7193bdh,058590b77e010809ah,0bc220b3ea09bad3fh,013fe7adaf8844b3dh
 dq 0cea05c918b3349fah,0bac0837885fb577eh,023f69a85371c37d2h,046c51f01609ec86dh,05c464ff0f289ab8eh,04f6bbc06931bda17h,05f251f479d8a0534h,06defeda7e0a50687h
 dq 0d7a0076b2a13791ch,02e16b3c0009ab917h,06ebf0612dc59c60bh,0c44647f341b45872h,0867316677754ae87h,0a06c6792dbb6527bh,069116b4eec505566h,0e433b5d1a92863cbh
 dq 07700f277502ec49bh,02a92ed0b52ecc6f7h,02291a74a4c6ec708h,0438d889d1e2a7401h,0f9e8ccbfd90d4871h,0569fa9e65a367e9dh,02f0bfb10478b3f7eh,07b7b2910d530557ah
 dq 00711425b47bb4081h,08bb280ab1b706d16h,0a6e64d25e205c022h,00f74593b20635f58h,099e4c2ba77d819dch,013edc90b1da73133h,08787e88c6b9cc2b6h,0720e4f8d3109b464h
 dq 0e1a5ec108268669fh,059c7106059613ee1h,0b96718783767f3f7h,0b372cd0cf9f8e27eh,0225e1fd5dde2e5e8h,03c0d9d0754c97243h,0267bbce0cbcfe10ah,00000000000000000h
 dq 0c8de38f0951b0fc7h,0143865ae9997db67h,090d2196ea402ce31h,0e9d5810ed79f747bh,00e84a128e40a2de1h,01a1e4e0f5bf13646h,0e905671fc46c83abh,0e8abf2df074fe6fdh
 dq 04ee8310c663558a5h,04a3e8a9942c6b240h,0bcb8ddbb71d38b19h,095288443452fa5e1h,008a9c94d7f794423h,090ae28f3fb5adb30h,06669909c81569dcbh,0a4fcaf1b20b5e301h
 dq 01e72a24c9c0f7cbah,0ab1dca4925753f48h,0c95600cc7a0b7b60h,0f805f35c505708ffh,0bf02a19b58c7d6cah,069a7c77bcd71233ch,0acb298a6b909fd1ch,065b64c39cad299e4h
 dq 0b667c437dfbd07d5h,05f72fa773e076dbch,063f9c23783e2e587h,0f6395585bae7bdceh,092b5700272cb5c77h,0155cca0e74e4896fh,063dd1c7b4aebf251h,046fca4460dfd616bh
 dq 00d5427a64a3c06e6h,00216a5d28f8b6896h,00b544fb5a19a6072h,026dedda37aa6b43dh,0fd3ccb18a907b0b0h,0b0d58fcd21dc7981h,04abf025d8251d264h,04ac525e10455be88h
 dq 0ea1bc5c6bf3cbd24h,0435c0f205daaed50h,017e4deeea2b8cb93h,0a73f01cb791f0fd1h,024dd9dbba8975308h,061c8cdf019c05080h,0028910ffd3f0cea0h,08e1f5aa470c53818h
 dq 094610ddf07ca9121h,057320006e7b8e790h,0341d7d595f159f44h,084fbeb80cc8c3453h,0f1f31b8aa6559196h,08c65c4b634d5f7eeh,06413aa44fc7009b1h,09890bf5c387b18ceh
 dq 0e6fb178ff7052cd6h,0080d8910c39558fdh,083028efa665e1276h,0c4e6b0fdbe1152c5h,08b69c1097fdd4d84h,0458c196f49fd80d0h,01bdb0fca9e6f7e35h,0289f32990f67ea44h
 dq 00048ddc0ea54770bh,054ebd3a9b022e3b1h,02a058483330611ddh,080c6a6c81b5877e1h,0b0fa54bfcff087aah,0025a72547b23e613h,0f6541b80d321d9a7h,09bdc6775f2f4cadah
 dq 0798f251e604a0785h,009adde5323b2da9bh,0abf567ada9ee2e90h,03cf77fd6bcf236ddh,092ae47b92e82cbd1h,04c72ce25635fa576h,0458e320a3f94ba57h,095101558791bddadh
 dq 0f749f9ce5d1b298eh,05a5fe99a6e195e62h,0dc63fa948e322dc9h,0a7eb7ea21d9f953ch,090e70e22f7137f33h,0b705740da8e7e804h,05e17f6ee410c8b32h,0d321a8ce3bffb874h
 dq 0af20ff526b1fcb53h,058dc62c03f9feaf9h,0092fb6e446bee5aah,0a09ab7a84e7e693eh,0bd33c7fa0e2ed1e1h,08de934bd04b12075h,05ecb5d92d089d838h,0178772fc5511ddb9h
 dq 05987f84ba1ad8e77h,01ac0f9faa9b5eddah,07a4689480930630eh,0e0f01b08ef7a8eb2h,01e77fb683dab57b7h,05301d43f08d8770ah,0d77d54c7d3b8dcfch,0c0e880fe1613a82eh
 dq 023c4ef3cd9fc7605h,0fede7589e4b0ab91h,0e5b99ff8b5b39908h,0895b4dc82a4c298ch,069e45b1e8ded0162h,08591d45816a22571h,0bbb26a5db2a2c51fh,0fa0640917cc73176h
 dq 0928fff475939b09ch,031ed2498e67bbc22h,08418cebc1b3eb0c8h,035569599407cb4d4h,0a7d9dfafce49b879h,0902cd051a0372f39h,0e580c966941f6f05h,0ecb2a7fe877dbc9ch
 dq 00c1a2d66de30e91fh,0b227bcb4d34cfef4h,0e8dffe1f2dc28995h,042a3efe786276af4h,043aca6baad6ccffch,0190e5b0566f1cee0h,000c743f900ab4e85h,0aa4d94a768a5b59fh
 dq 08fd0f75072d8e32fh,0e4db040707708ba2h,02a05cf50d5023c6ah,0cd2906dbbd30bef3h,0983fbca4244b810eh,044422e7526770c76h,0d4719881e782b6f6h,0b07d148b495c534eh
 dq 0ec1c9601ee26cf5eh,0568cfc42f260abceh,06efe8055937d67bdh,0cc2bb2c14d93e53dh,0b28e411a8e8fc112h,04b0d9d61545d80b0h,0c6b5535370b3df0ch,09f9d95083dc94bb8h
 dq 07482b3ed63bdd479h,047b726399f351e10h,0b2f56dd203e076e2h,08f1d7e83ddd77c27h,0cb6760100f1843ech,0daa064766c0e5a86h,03974c03ca788d8cah,00d345c92d3ccb0b2h
 dq 00455871e7ecc9911h,010f3680bf231c35dh,023c710686837b8d2h,0ef27e0005ed07658h,0c3312d3bc3c2bc83h,07b6e70461853cd52h,02a5f88801ecea472h,08a8bfbca4edd012eh
 dq 08ff7633c85db8979h,045581a67bbd0ea0dh,0801f999436d18e53h,0b1241e82b1158acch,0ee356f4c2effa770h,03b0cd442c2c1cf8dh,0b29a7e5d565e6319h,0bcd4e8b672a22480h
 dq 0b4619efbe3e423fah,0191e7e588eb03f28h,0de651245edf3857eh,08253da7cb27f014fh,0c5e14b110fd7c1fch,0f76e283c42fa3659h,08ab206b941e525e6h,073783c84571737beh
 dq 060e158231d5060e6h,065a606780dc32f33h,02123acb79f22700ch,04a031bee65091c98h,0f2326d9ad75dba14h,01fc2bb42d951b79dh,00000000000000000h,010c67928afb29ca4h
 dq 09519d07a82a1601fh,05ee5ef455d957cd3h,06424e50481911e1ah,01335480dbdd6ccafh,04e90736f97eb26a6h,03260a3870669f5e2h,0c6be71ab5643ca64h,0084fe54e30a7a88eh
 dq 083a3b45fad7e7f78h,0a17c14a14b45a139h,0618420d681c33816h,08c95b73ed9b690a9h,091282189eaa412c3h,070b1416242d8da6eh,071ff59d56fe0ad72h,074d62a6a562cb657h
 dq 0680f808eb760b65eh,00e1591a5e9ebc284h,06e92bb4bad41754eh,073c970911ed13e24h,0bd32be289433c98eh,011fdd4be1453dcfdh,0c5ed4c2d00fdbd44h,092fe291bd5f84665h
 dq 0b3e6339773c63976h,06362b2773c2db21fh,04a690b363171c6ebh,025733c9b87f9b667h,064ce3defb01a9975h,0ed0b082dc297a17ah,04f6c6e7858103272h,033f8cb2be18eb01eh
 dq 01d0d2ded53058ef2h,07893d5c104790b47h,0aca791f36b332348h,04f3256663769d711h,0c29033b4a82b9a02h,0eb9251a2732acbcch,00ff33b4e7ca2be65h,036bca6caae22d963h
 dq 075a4b29546c96beah,040a6158c8c3fb932h,05ff740ae67dae9c9h,0b7fd19b6129bfce4h,03a0590dadd759265h,086fafd83788a5c05h,0c3cf261812b85e70h,03dde535d7b9b3433h
 dq 098f57d570aafab37h,0e2a58da7c4148f29h,08c268496aa4cccebh,0ea6993d64341f4deh,0db1b6c5fd90123a7h,0d7783410f8c5dc39h,0411ab1678f9d9ecah,0438eefd18b066e0bh
 dq 0824b4aa9ed34b1a7h,003ab609669c33b03h,0ca991c136142fa10h,0e7dfcfa81a9bcbe4h,0dfdc26388d9e889ch,06c645544283b11e8h,0e37a43c3c72cebbbh,0af824b3eef5d316bh
 dq 05fbd7ff8216b8ff1h,03f823c20564a93eah,02f37ab6375dee221h,02571e5a2bfcbba74h,097268653b85e0a04h,089726f881c16e518h,0fc132870fadefeedh,0bd6fab9b77246459h
 dq 078408d89834726bah,016ae67ec91ed32edh,0572b8a63355dbb98h,09a285235c5568d99h,0604c89df18d72d5eh,0f5f390245ba21c43h,0068e011884ad4cdch,0f7344302e7dea13dh
 dq 0607978508cbefe74h,021147f56037afc70h,023a6da42ac688c1ah,0b38059d9a523f658h,0a87a107cd5851d56h,060bd63e46a76d6e6h,00ff45868ab95905ah,04440c1acf587df0eh
 dq 00a258480e1d1e029h,0fb902a0999c7f08dh,0a5b9e37930ab6e04h,0039788da607e9842h,03fd813d80c98254ch,025056c875c7e9094h,0c028c268490b9b1eh,04bd9f49da684d28ch
 dq 09657565a33086561h,0587fd4d8ad638339h,0b5752acc3cfd577bh,04cec6f1cf1f64885h,0a6f48ea867be1c59h,000c9077927df8de0h,0d1041089214c58b1h,0ae1c4c80add22fb0h
 dq 0757d2f290beab5cbh,08361b582d5bcbeedh,0cf0652803e2125edh,0583309336d0ce901h,00d589d1c930efb23h,06bb7d30c3b0c7564h,0de5271328f18b929h,0c15826a459cec344h
 dq 00d694b19bc82c8bbh,0058d8a003eb1e27eh,02fcb3ccb30f8a4b8h,0252c9dc52cc0e266h,0ef6e784caef69f2eh,0770d7e9bbd2dea43h,089b7f1dc435ba6afh,0a92385a3f06a01e8h
 dq 0120d5ba7d5f63fddh,0bdd358a88c309babh,0471f64becaee008fh,033d305e2241586e4h,081ee5f94e5a0f62eh,091f6ec951a236c23h,07f4596de283374fah,03ef8183fb9f0322ah
 dq 05074179cb03cd950h,09d7f50e213b30741h,045753e9cd5450191h,0e2650cad4bed8f9bh,0e2abe4210e899943h,0a495fdd31695c223h,0463a29e4b1e0fdb2h,05f76641290298783h
 dq 048e833e768962a13h,0f79eb18bb686ffa6h,074a3624e202380b8h,0e75238c4ebdb33e4h,0961ee54092a07f67h,0d96e1c9d830a68efh,0168db0d4c99fde49h,0a27fee017ed18af1h
 dq 03535a3969fbb0dcch,0dfec01afa7b9238bh,0d3df129e150f771dh,0138fc167ca6d50e3h,0c0897bf5600d34ceh,0f24dec4ee74f90abh,0b05f1c6777be3461h,02a5ca5472cee9dc3h
 dq 02dddcc488d4c4e15h,0cc636be7ff36c8deh,0278c27fdc3996192h,0a77181e87c0e3cc6h,011fc7945519270fdh,0f72932e0f09675f9h,0959277caf7a01466h,03e772926179fe0d8h
 dq 078ffe2f7dc7165b2h,010349a1d57976e49h,031b735d55feeb860h,0ebe83ed4cf2b6b92h,049d89ba5ed650090h,0799b02791e2d0648h,04605ff64ba2088d5h,0a23db3e7786dcb04h
 dq 0a88f982337bf8351h,02aeea67db3eee078h,0d86618de5f6d45f5h,0fb7f8e91da1249e6h,0af30438488f56ad1h,0efdde8acb2007102h,0c1019afd260975bah,021fc90e4e04fa5efh
 dq 0dd2c98e091f3ca7ah,0a3a46176ab36cc5eh,03f08904367e3367bh,000000000002c43cdh,0bbf0fca1ad7eea04h,067eefad8622da708h,00b79d207b7a91019h,05dc060aa06b3a924h
 dq 0eb3b44257d3c11edh,00c88161b28968a25h,0f159a8ca8a526f55h,0a15bc4df6c7e9adah,00aa78d744df06246h,05e48b50e97efd0cch,0cec66d14092061c7h,0e7215f615a701546h
 dq 0ab7d89aad1d0f1afh,0df712c91339d678eh,0ce6dd30a9637f808h,0dbf7e54c12b5ff82h,008c18090a371a8bch,00bf0616adf195c5ch,0832bb7cc0e5f7cc1h,07273b04e36e4bc95h
 dq 080fe40cdcc363b3ah,0755e2d2745b65530h,0514fbad0bcc88a70h,085a8bd68f7d5d6a1h,08beddf687b6a7b04h,0068739328a94dcdch,0da82ac22457a38b6h,0c99d7c7d9a670b3ch
 dq 02c5094e73bfcceebh,0520d6bc96f7b682bh,0540e7f2baac6aee0h,04f32b11fb022ceedh,0451999244a6a5b89h,0083be71db0212680h,017f48c831cdaf3e7h,025db22229648fcc2h
 dq 0cf39fc8102bae789h,01a4a2dde03930410h,0f89636b55661ca74h,06414f89f40061a67h,0dc75a15818cfec06h,0aee03e4b6d30d447h,043c35bd5dccf4174h,066bee95549e1e130h
 dq 0f2d3e63a5beedab3h,04bca23cfadc06fd0h,040063bf3eee0b636h,03961671a4eb74953h,0dfe7887c6af8389bh,0a644d95447868324h,0bd8bcae37d01dbc8h,0a80636ff8f0e704dh
 dq 0e2cd50eb88d7f120h,0703f02c808152b4ah,043fdfdccf9cce138h,0cff760512166fee3h,0f0746d2748d7b160h,044d7a7cf02e6494fh,0e1c5f152f7e6ad00h,07e55bbe1689cec4eh
 dq 0022598c72b2e6c30h,0d6a98806b01af610h,075c2c1df0d91d2d1h,0139130321463cbf6h,0dd5c2fe23d655674h,02f683d5d2c2739d6h,0761c6d4196d5a628h,04875c23d3c0c0eaeh
 dq 08bbd06f4ac1d67ech,05a0aa03507ac0b65h,013a3cbe7b65ccc37h,065509059fa77fafah,0073e19f630e2273eh,0d7cb0bb73526878dh,0bd55528aeeb6c285h,0fda7caedc3076732h
 dq 087600df6916cc836h,0ee5e221eb45b1f73h,0dd01d0b57b3a64a0h,0910d2806c9debaffh,088ee3d7ac83d2e82h,06e3cc01ae0f558dbh,0068b0cb07dd502c7h,00c2979a55c091f57h
 dq 02bc4e224c6cbdbd5h,0b693227162562a03h,03c2403c1c3d08846h,0ac049b79b066b072h,08bf6bf612a9d4184h,04d68d9ac18fcdd7ch,038d109ddfa53f996h,055544d0d07608dcch
 dq 0f40ab16aebf1bda2h,07d8d22aacdf27c21h,071aa104f8f582ecch,04b65a49dcd89deb4h,07ea0400483466861h,0c952d5a38908a04ah,0a2f4749d34b2c46bh,050d477f52dc20415h
 dq 0a3c3c9c7fb973840h,04cde70e221aca314h,030f551dc399d2f4ch,00688632d22b90023h,0b986e6e5b7cdeb90h,0971b7efa5eb22ae3h,0417af7f055d03182h,091c84b634151741fh
 dq 09b4bb270ea61f84fh,0aae8e8ca075f4f1ch,07ffa3b6a6dca828eh,0bf947a49d78acce3h,06cf85cf296ec3846h,0f849b1573857b9c6h,0a66b648daab99ddch,0aa262b2b2e0d8fb7h
 dq 0c44d2f3485d95204h,052ec4a9983c1154ch,026fed518a0824c03h,07b92d4492ee1daf7h,028445056f9d79952h,060a39139c3742ce8h,0b8a7331131c4faech,01a6b6ba2c24901b9h
 dq 0123990ef282de22bh,0b79b61629af9d859h,0ce3288a68ebc4f55h,09d88868f7f9953f2h,042909f17323dc42ah,0007917fdcb5c1371h,0a1f31a62a842f58ah,0b18bdaaaa56b1e14h
 dq 0af5e4bf2ca1df2dfh,048cb484edf6ac893h,0168fd123843f2ddbh,0aadda7736bfddb31h,080f25314185aaa6fh,018c1405f7a215500h,0adc11f93ecbdaf85h,0d7cc0ec8fc550f2bh
 dq 0eb10cd6c543c16bah,0cbc34491b5da0486h,0b99d666a793f789ch,0ef174a22a8f48f3dh,01fe5eed3faf18326h,013dfbe63194e1fd2h,0b6b2a79a183d6cbdh,059512c928bcafa4eh
 dq 0b7e47aba949c0993h,0e85b324184d75ec6h,0a327ca14ff46b7a9h,003e1510d24d3b7d2h,09e5151de8863fe8dh,072f3f9a0af8dc616h,0e4ffb58b9c8e3c90h,0be4e2f8808f52fb3h
 dq 0abc071859de62c90h,074b3c1d3d701ac8eh,00144982908c8f848h,063a561918876a220h,076d3b8432efa794ah,0ed353e315407ba1dh,00f8ef1f55f83fe09h,061162a32340e21bah
 dq 04a16c01c0dfe83b6h,01928202b75034ff5h,0537b79833cfaed2dh,0cad14f7a0a69e9c8h,00ebd66dfceb332c4h,086379d4206e58786h,0ac14876ca5f60b4ah,064e4f5114ecd348bh
 dq 078d033f29e4c6973h,019d08f26f13ab906h,0fd64c08437c97d0ch,0998af77f5d46fb68h,07c0eefd880afb03fh,0f7455d5359dad7f7h,01e098f78d3d0c949h,08558c10d4cae6394h
 dq 07669b67ea69aaa39h,0ffe4d2b841d8330dh,0eaeef18ca5e69898h,0fa2e05e0e6cc1426h,07c9f49629671a6dbh,0a54ac8f4551b7507h,06614aacac5cb8531h,0757b8deccf347085h
 dq 0798273385b526496h,06c65b3dbf66752e4h,0594793696c1823d6h,0b68b74744bd18136h,06ac95a5d0a94c154h,0b497be2fd727efa1h,00edafcb2eb977334h,02357ee388beae15bh
 dq 09a31dc48b4d30e66h,04a8a8fbcee701700h,0e9f194a0c21df9b4h,062cadc0000994e48h,03e05e8e94246dbfch,0fa4f58e1383befa8h,00d60d6c65904ccb6h,085ec07daf7c60bcdh
 dq 07c0b03333bcf04edh,082b2b6ab9ec5e9b7h,0159034cec9efc185h,010122afc3036f7c8h,0e86e666aca3ebebfh,0f7dabddef6dc84a9h,080bff72cc5d4fbc3h,0a229862c84886cb9h
 dq 0fec9958d6d79086ah,04d492a9aa2516ebdh,01f045d2c2b6d0c6ch,042986828eefb51f2h,000004d56f71a5df2h,0b449b3a281800000h,028bee1a5f31168ech,040e04b9151a9c559h
 dq 00713a849954663c7h,0ac783d1097ea6697h,0e75deae6daa8b7fch,0877e2557ae0e4e5fh,097a4fa5a10d4a77dh,0cc9492e08878da6eh,019f7e594445837d8h,02599ebd7c22a2f6fh
 dq 08e1589a9fe744311h,0bd151a653619a18bh,035534bb223b56eddh,04a1b801a7a8f7281h,0bdb80a2629990f23h,0e6b6887ce78952e2h,0988c7bde5f2d68eah,0c391b4161c4143d7h
 dq 0e3c6aa6e5a0aedfdh,0a8d4ed69a0d4bd73h,0a43c914188a4ca1fh,02fcffd4a2e1e68d6h,0a9211d22535f16bbh,07fc72daddb04e584h,0d4e615563dc518f7h,0c482755585baaf07h
 dq 05e3213e4e4a63ba9h,0cfff32c1c08dc908h,0708f1f54356b1f99h,04b1554bd3d8e556bh,09d20fbf3dd930786h,0aedc9421b8aad9ebh,0e936877cc24e61f5h,0ecae4e0a976583cfh
 dq 0dd56cd8eed72afb6h,0f8d2231b0777fd41h,0314b2a1a2865342eh,0638dd7a71e1890ffh,0e0faf3df0b18d54bh,0361663345cef8325h,0b5d8570205ec9a61h,0cca8ff478f640698h
 dq 0dc94870aa9d5d791h,0c6d11d09f736c679h,06c72a09098555ea4h,05cc6db793fb7d3dbh,05de6480497e034d3h,09b55e4528456d428h,01b0bf9065e28c529h,08c482c120f51e086h
 dq 0b03ff468a6d6b1c8h,05f9aff663d6800b3h,04f21e99b1b9451bfh,0cd5f3cb2f7bc7ef5h,049a175a4a5c3842eh,0c4fd1b8d2c218af1h,0629a2b29b1c6c3b7h,0387a61fc5db52532h
 dq 09581c8f4aeb5817bh,0db5ee3d96331b959h,0305d392d8de1d69dh,0f72dbab245ae4b0dh,0aa09b5d9a50a5c18h,076ab41ad540c8403h,0dcb42dfb49a315e9h,0255c53eab8f24c49h
 dq 0285097c94187d2c4h,0ec6dc01381d1ba5bh,0124032cd336219beh,01f4464be83cf4752h,088ccae369f52a560h,0d44dadc4644104b8h,0b8d0f9b11d77b870h,02b4d1165fedef920h
 dq 0751614350491d2eeh,05279d6931fb64e06h,0d1ec22cee2876510h,069bf4549945aedefh,000390d43e0c9d980h,081f71c330caf4881h,0fd0b7eb1d9b82300h,0d3f97ded06935efch
 dq 01aee0199ff02e9a3h,0b4944c86f8fe0570h,0738fb2ce06603514h,03d1f763653c93965h,0a45197e3fa9b53f1h,0271336b30ee07672h,0f9f193def11dd776h,08c1b10d76d875a6ch
 dq 01bc1494cbb49b9e0h,0a1b70ec23b8c6452h,06086a5634984f799h,02a2f076a3d5f1dc4h,0ceb96ade714842b0h,064c560fb28b33931h,02790ccb0bca5ce3dh,0c2bc9302ab8414b6h
 dq 0519fedaf410e1ba3h,02b3673f0cf1af739h,0826d88a772ebf685h,0e9ea37ad7b4b618ah,0dfe173cd1ec982d4h,0e24c498704659344h,0a26c8add3ecf3c57h,05450972585ec2f87h
 dq 0d53094a186a62414h,074c1c3609ddbbdcah,0240856497e9e12f5h,072d55445e5b9f09eh,0b0f8efa1979a7de0h,0fe7077e648a9486ch,086bba8c8c57ab510h,0d5c460a705352be5h
 dq 0afe750c9c617e96bh,022bf26debea2e77fh,0c974f66854e3bc14h,0152f262c4eb25682h,0b0551e006d1e7819h,0f91d7a1537ebddfbh,066c8d5df2c1d2d2dh,0d0fcc0c3b01ac2a8h
 dq 0d34619911b4deab3h,07e37cec8e9342e3fh,077d28209213c9dd4h,01d6a850749195068h,0805e70b3f67b3082h,0820f5af899d123b3h,0cf41c16f41e7693fh,03a1e4ee00dbc8c52h
 dq 09faa7e99193a6ceeh,0d00d962c50653c50h,00589920558f31cd9h,0b09f49c2e905bd30h,0af1eaebde39d9611h,009f069f5588015b3h,0a0c6ec13b0cce811h,02efcd47bb0474d59h
 dq 045fb51260cf3243fh,08069b496c0ca2882h,0c2a2ddae77df5a04h,0de52b1a14a887324h,0c60d0d95281ab8c8h,0e76db595602b71a1h,0c1b9df7c666de937h,04f0ae97b1e6c6b22h
 dq 0ce2aaa89c2fd4423h,0d8bc30b39ff573deh,040d1ad6e5849e838h,0d1857640bcc91957h,04cfc0acd318f1388h,0278fac2a56af1c2bh,03af7d64ba10ad1f7h,0dd74465af7292a56h
 dq 07577154e929c866ah,05e957e56cedcda63h,05e753e355e592435h,05a453451f341cab5h,0c78d0f896356cdf3h,01332858d4977d298h,002963f8a76cc59b7h,0681bc382eb5f3750h
 dq 05d47a187f3be474dh,065136704779dae9ch,0d4bd875b859bb589h,0076233c69220074bh,0a2f2e37cc651fa15h,021cffe40fdd0d655h,042d038c9bd1c511ah,08e28c6cf9feec3f4h
 dq 0832ba8e28492b38ah,01b86b668b578fefeh,034d4a873cce7aab1h,07d00a833985d0137h,05a36aeb87c731345h,0a486cf0c37bd0baah,0695b28b9ec4bae8fh,0a1c488452d89621ch
 dq 07421fc8573615355h,0b011b2f326a6c79fh,0d30e7154b89302ech,01e3c25e5b7a88b87h,02ab6f9f1e8db7950h,0e0ef73bf6ac184bch,007512089a74340e9h,061477492abc024e0h
 dq 01a08e52887e5198bh,063985b341eb760d5h,0e529830db40561eeh,096d42430682e2eb6h,03542fc3407189768h,05a97c2bc6663cd9ch,0580e0a5aa21d5ff4h,0b1f27ae3ba80e25eh
 dq 0b9b1a88c763b1af9h,030e5029999a77c58h,07a3c9aaaf40ea9f6h,0ad7ccc71c3a87c39h,04a7af122e19ee721h,009eb0797c3ee23a6h,098604e71b1f38a04h,005f0186712b48399h
 dq 0eb0bb1368ae00a75h,0a7c01e8c376c9b86h,018f91381c802b720h,0eb902c3aa1cb4578h,074d133272b9336c1h,02a760d13f943088bh,0f99cd7bb2731c943h,05b93d1387b6954b2h
 dq 0a3b4e1862890a2fah,0755cf5e6cacbd44ah,0b38a2d862dfc6625h,03bcfc0a950a62905h,0e1ce4fad4f5bef5ch,020b73d937ce81f67h,0e137fb52b9d85f16h,0bb284b512464b0f4h
 dq 0241c994c657b34c2h,004f92ceea1df62c0h,0d599963cd116e1d5h,0d122d125e652626ch,0e2b4e70b2e0b8a08h,093e862b13a424dbch,0a7b273d7094a6241h,00000b0a0dd0de01ah
 dq 048049864fdf1ab01h,0e6b071f68edc702ah,040a5d23280d90228h,0815c1965f71daa50h,04a182d408b487dceh,08f3d8dcdce7851d3h,0690be323cbd0c50bh,038a02e0d5d6b0558h
 dq 04f499f75adde85ceh,06f992832240cdfa8h,0ef7eb9c390561481h,0817abaae9ff3da45h,00a797e20753e8b93h,0c3259392b43de060h,09e45ef99e903b505h,0a1debd1644aab784h
 dq 095c7ad168620bf0ch,0a575841d994e7626h,06f35d74a68315054h,09eecaf932c8ae732h,00eb4e8aef843731dh,0ad588eb009451a23h,03775fa2fa64aaab3h,068719e0cce6dc403h
 dq 04192ed4e746f76b1h,004e3aeaebb7b5833h,06da118ded26dce0ch,0e8bc936da5fdc6aeh,030d4c0658c64ea8ah,0ab541644a6ad2405h,0b97a9cee45f211ddh,0efa7e1a01a360fffh
 dq 0cb0b7dbddc62cef1h,0fc47bcce27f0ac71h,086e371ee8d3f05d5h,024fe6281cdc6a39eh,05659645387ce1ad8h,007b44d7881433b58h,08c8edf66f63d02a2h,0a084515f6013150fh
 dq 095d703375611d960h,04261ea87d19dadbdh,045833a5e9218c247h,0966d51ed4d4af794h,0fe128fc50a8ef240h,00406613be41a950ch,016c7a91010df01fdh,0c7682a35b33e5743h
 dq 0663f1de9849b1835h,07ff653ddfb7ee94bh,06ee1473e06aa1211h,0126b3d9d7950c592h,0e02385476c77b5d6h,09409c74f7f247edah,0339b023269cb95c4h,0e9da395d7d347a8dh
 dq 09d9031fb3333d848h,077143f4d5cad6eb5h,064338ec6d28e3233h,0c585cb2f497cf0fch,00a4619fd00f469bah,0e1ae540c5fd5a0beh,0b2ca655aed0f5f5ch,00508a4e2388f4db7h
 dq 049e8c94190d0e416h,02f27fa137b4907ddh,047a6305144044c95h,0014406141bfc941ah,03138584e1fd44328h,0fe271d19dbde6d68h,060c995ec8e2ab445h,09f7d737ef7985605h
 dq 0903d9b8014409ae0h,0b1ce93aa1f26631fh,0da46f85a330cec13h,03fea75b91804018ah,0fc5e1414052f9166h,064a4b61403852ccch,03cf0708112989563h,099d5ae1c030e68a5h
 dq 08ff69d5d4e9d5394h,0193faa453427f2c3h,02ea06818b0629153h,0ae665efe3593a529h,0eca7dbb4efc55123h,01571f277cd1a3ae9h,04deb38c5647da508h,03473349e84e27efch
 dq 0827001a723e51016h,0a6b73f3c8cbc9090h,0db2cb53deea84d70h,09b4a6f04e8d1994ch,0bc218a912fb44e31h,0c515dcd83ece0e53h,064578ce6aaa57ef7h,0d9bee1e8731eae9bh
 dq 0226c6e7850365fb2h,0b35949a1c933b6e3h,0f2a5ff89c9d12a23h,0f3ab23dcd7c50bach,04de93071d6b92639h,0d9077648889a1c06h,04bdf46a2579b9747h,01322b3876075798ah
 dq 0148d651b5206e8d4h,0105cc2d41543753fh,09ce9baa4b6588b1ah,02c9fb3f4e053349bh,01222822de82966d6h,0ecb2f83f6ffc6bd5h,067a47b7f111d9ca1h,0a1d8a2ee675c6b9ch
 dq 056b685cbfdc2ae70h,05f536b7bfc4da2eeh,004b1d4f424be5dech,08dd93a44fb104474h,0f33e2e65b9626dcah,0a0bc521ae81cf876h,07514ad1ac7c38f9dh,0da354feae54e53c5h
 dq 058ed110650ef929fh,0a11b0446282514ach,09af582121f237b1ch,0979d5f3e6350566bh,0c9d52e5d8923aa60h,0f31771979885cc1eh,0756de720fc3e2da9h,0bd09994fcb85bf22h
 dq 03eae702cbec51203h,0341202fafdfef5c0h,0faacf9ff77f0bbadh,0d4e3deec95957cc7h,026a59e545045b2e2h,02d69b1db885d8d6eh,005305a1a23b8dd37h,0002b232021c3f0c4h
 dq 003a381d5922f8bc0h,03694746c5faca361h,0c388805c8b03944ch,0a126c10363de34f9h,08edeea77191d163bh,00cb67f9d1651e1f7h,0c9c63635e9d3fa81h,0eb2bfad98dcaf6d5h
 dq 03b11b393113c989fh,0bbd3cb719a51385ch,0f7907e91d810b718h,0e0b64a14877e35c5h,006753b471638e594h,07824a5d8d529ea15h,024daafc8a6142276h,03c2ea959f4c2ea1eh
 dq 0e80041b4f8a5b69ch,02bf4218196367abch,05625c09faaa62547h,057c11accbecc7e6eh,08e948660e0675f8eh,03a03367f6de55654h,0a0ed4e9d2a9972ach,012d7ad08d5b295e9h
 dq 018a4091a330398c2h,028de4e2cc34a03eah,0285503e374bd014fh,02f2da99afcf2693eh,0982891f1f17d1b65h,092b60c767734d534h,0b401b218c49ebc8bh,01207228a28f45c03h
 dq 0e629f213c44f9096h,0a88ec69c05cf66cah,05986877935ff18bch,0f08136da1f5529aah,0c98812272bfdd0f2h,0891c378ddb336e58h,0771d01be2d30c050h,0d8eb31dce32d6407h
 dq 0a66849698f888892h,0d57c487e6034d850h,0ef34c5be4ee16cc9h,07591eb7db0777331h,0fd4fd397e194e9c0h,0c95432ca76d0b685h,0a349e24df93d11ach,030fd602b27898659h
 dq 09c6bc3bd7be2fdcbh,0684984e2f13992f1h,09afaf042c5e0333eh,0ee587a619718a729h,0d4d7e2911da3f1cbh,0cb61ce19cbfd847dh,09632ef969fc1c7d2h,04c346211aa53bb6fh
 dq 0f18a25dfa6909f81h,0b6ea7b02694afe1fh,03cea2152bd46b6fdh,0d9540c704f80a666h,06e4a2091531c77b3h,06ea9278464b3036ah,05d1707aaaa1be8e3h,0b8739e53c7124227h
 dq 021b7c64ef7fbfe8bh,01af529b4665fb8ddh,02b5244b934b54268h,0930f83ce32e629beh,0c201afc69888d22bh,082f1ba10f05faa2ah,087104a41d6d06601h,096eb1646f2b6f60eh
 dq 04c1993f1f7b79c4eh,0586c9f63d08bbd4eh,01b71b46891e37383h,071b50e0ce6f7c7d5h,011d08486444f3890h,0b5727d0c1de23611h,04ad2e5c834bf6814h,063306288c405268eh
 dq 0da93be7b4cf3d988h,0f37bdf6a46091ec2h,0616da24077e6deebh,0e1de518c5a4ff9c2h,049ec536b26e0e834h,03f3147502ae45e19h,08d89ab3cd9feec06h,0fe8fee1a000000bfh
 dq 0269dbf2358cf3b0fh,06aa3f2366376ba03h,094880b7d6aafc5bbh,0d8d44a91c7fc546dh,048f8417cbbcc8e57h,018694be6224d65fbh,050f69540c893a55dh,0ba04b1d5fa1f5409h
 dq 0edd5f06177476ab2h,0e97f7fe26bd0b4e9h,037ae6dcb70463d87h,0d4aacad948cf1b96h,0e70fb5ad1d40a5beh,039463d18adc2056dh,02cbae56669f171e2h,0c8ba49042978a1cbh
 dq 048e387dd61ea13e9h,00ef13cd3bc7c26fdh,0fa85c9e6308ad051h,0d43d04e6176dcebch,0559fa6bbd9cf955ch,052d3d12c9bd34a26h,039b8b213cf9b4698h,04fc255726ebd6547h
 dq 0b5672900b2f52123h,03191925f9a529607h,0eafd1b2f13297472h,05e7ee842a4cd777fh,03ac06878e048cb48h,0ef0d68526823c8a5h,0874b8b4d3abdab05h,06cab3f7c653a417fh
 dq 0efdf2047453a30bdh,0c7cc8f20af7c0f74h,075bb3c42a939a143h,020b453a877a9dee4h,0f7ec56eba248963ch,0fa554820868d07f7h,06ed1d74919b5d039h,0091259c140c1e665h
 dq 092ecf9fc58d9d97fh,0570b8d7362c52f1fh,08255be83072261a4h,0e9f0d255f94afcb9h,01017cf2485e118a4h,0739394e519c77c9fh,0b21e5123833a435eh,0740291c75ac73180h
 dq 0b6c392392c6b36c2h,08e8622a4f06b22eeh,0b9b3486597cdc3ebh,0e70c533928bfe869h,02fa402c2a6b8ae0ch,0292d0b4e377c3d75h,0956aa26f69ffe235h,0a1ac9d3e92364af6h
 dq 02d91f1736eca5896h,0cc73078777981624h,0b8725b8dbb9bcdafh,017c02d193abfe898h,05d4929530356e3e8h,0c897d2353f1a36b3h,0412e6dc2eafc4465h,07ce332ffa0f6a563h
 dq 0f5cc18bfae1d8dc9h,063cc4bf498e37c3dh,0fdc983131949ee2fh,01e6e104774f9ad62h,0e4ef029dd399da00h,0ef2362793a816c15h,0e885b17d53d666b9h,0b2c0c651e22b55e3h
 dq 014f7632796d7a9e1h,0b9224575b53a0d7ch,036307a07f1e1c834h,0517ceabc718ee4f2h,09fe615f773a2191ah,029f677a7d148f96fh,01c43ea05ad72d3feh,07c851a6a824e0ec7h
 dq 05e7311868d66e7ceh,0ae924db47db51e27h,05c61a85484f693b4h,01dc4cd7b28dd7f8fh,0767beeec29a2ae1ch,09ad80b35dbfe9d2dh,032a13c03b79c78e6h,0c92d911bcb0e0cc8h
 dq 0a87875cb37e06cf7h,0b42ce96915a86dc3h,04ba236d2f35260d3h,07597677368a22b6dh,08ae7e8f6f5f4dbf5h,05a195f2f4f25f4bfh,0a4711500cfa8eb23h,0406156ff9e05d463h
 dq 0356d5eb2c9ed1f98h,00829062ad4d78190h,0fb4f7ea6bb41e648h,0240d9c7caf2c9dbbh,004b62e98dbafa528h,0c5fe3f6495a1d6ebh,0a4c2efa34214977eh,0cdfe029a0d2b8c27h
 dq 062f241435130c004h,0301448cda01b214ah,0c2e1404fcbd931aeh,0a44b133a0a5b39d0h,0c92fb45a74212b2bh,090f877562ea33fdah,0356a8d4d507afb6eh,073a92a8177252595h
 dq 0f1065ecd660321fah,046eadd02abf6b163h,09be0ff4ea235aa51h,06903d79380f8163ah,00f660926622e12b1h,0a3145dcdae1015e7h,05daba98ba1388fd1h,083b3d7b4ad4bcffeh
 dq 0fa4594422e0dd6aeh,0c9d422263039c29bh,033a535522be77754h,0cd9e4ecd119d0783h,00442512224818e9dh,0974483cff53c14bbh,018b923118dabbea9h,0cdf7db778016688ch
 dq 09f0f00d6c8e2d3a9h,0726701ee3a52a99ah,0a3a1d6770dbc9b41h,0b98de96a33883a05h,02508aed560840afeh,0643898c4d34ab0c0h,007cdc044d79ce5dch,01322bed62f7800f6h
 dq 0fdbb05db49016190h,0de9e34947e486230h,042650007c6dbd074h,0c3c4bd34b872e697h,03a250cdfd840126ch,0014ddc2393d4b50bh,0cd0acb2ea774a6ach,037d9128c158284bdh
 dq 02e0195cca8573210h,00b011a0cb6a8a4e9h,04173ac798ccdba65h,09efeb03d001957ebh,0a1328aab0e36c1e4h,0ebc1451a4375d2a7h,09b19867b99311cceh,00b2147b450929961h
 dq 0d8d45c3921b6b0a7h,078759434a71ed1f3h,07f7675b5962bca3fh,053c59d7ceec52fach,02b807796ea59130ah,0946e6d5c5e88ba82h,014c04b7ee887c65ah,0d97026a691b200fch
 dq 026be4e555e9c7608h,043784a5bfddaf3a8h,03b94952916089400h,064de442a3eafcf80h,064a5aff2359c7ef0h,0603ef86226a5880fh,08784e233e7b8bc30h,0d23e95d947b7602fh
 dq 0361cf4f1fd3cda0ch,0897461d91ada6b41h,0c48bb24696a0ed02h,0bbc42ccf76ec279eh,0ed6db67e8109317fh,0b46407baed730115h,000652765423097d7h,0701cde0c3cdde777h
 dq 045ea8b1fe0822fb0h,00a1a1ac1a88f7c20h,0997d64fedc8efd5fh,0b9ae45a75a118419h,0b170f4d70cfe30fah,0bea17b61eaa3965dh,0a22dc76e50386d35h,0e6cce848bde3c967h
 dq 0fe11b6df514082d1h,0b9acb8ddc1d5e16fh,0a4cee6ae4ff238ech,090ee53e3afc5d53ah,0fd4aab1bcf814a07h,046c770e05c4a0fa2h,01221095986d5d12dh,0ff10c39257073143h
 dq 01955809f9e122afdh,0e78ca02b6b788a90h,0f3916f6491121fc8h,03094e8ae0d224399h,05ac52bc262efe76fh,0c48fc59a0f06204fh,0f19b0372d7691b16h,0e406740cb427d647h
 dq 0760d1ccef89ad3cch,09798fc9ebb0cb112h,014a9440ef10aad7ch,07f44efedb814c288h,06f61304103eac1cdh,0e95428b5217109e4h,0c51d5b7c989d0e12h,0788d0fef6954d3d8h
 dq 08bb0d86190b33777h,0ae26b60519af95b4h,0dc639ff082897635h,0f357175ec681ed9bh,004d59d66876e5362h,0f2f7849f6e240097h,064ca2fcc6cb43b49h,0aad7b6fdd48ff955h
 dq 006fcd3e49f04eda6h,01f72b73e62efd20bh,070a024fa93da66bch,03aeb9131036a53f2h,04f8220933c80b105h,01956fa45789a0e32h,0012727ebce67fa84h,0bbda9663010074a8h
 dq 06a2939eb48da8835h,04a5616895285dedbh,0dc3dedcf798a48b8h,0ae565d10a7febf7dh,0705c48e72e8adedah,0390b424d2cd97c7dh,0784757043d8d4ca8h,0605c0081f827689ch
 dq 051daa0aab0828fe2h,018c9af7c6f4fcc61h,010804e5e351a292bh,054a633d2e31b4472h,01e98b94745e9a13bh,0861696012fc416c7h,0b2e37cfca60dea7eh,03c6f0aa7c8bcefa6h
 dq 0a1b58d536c5bef52h,0d6dbdec489884821h,0049e2bce0027badch,091dbf7442c6f02a2h,030a4dea301b2590ch,0957c2cd916d2b5cah,01560b1dfa9bf09f9h,0d85c22c69c0b9579h
 dq 0b5c0500d84705ecfh,0cdabc7ee2087d50fh,0e712151cf566a73bh,0adcb17eb7605b8c7h,02f9a2bdabe9ff578h,00b1591bddd4fab79h,0b37503a0ddd39751h,02516c3d8c7e47767h
 dq 0efabbe6fa3498e0bh,0c2f186a63a95e110h,07c9da8538a286dd6h,0985439c696bd52ceh,051d480cf8e4d4297h,0449da7ed733a8579h,0a070e2d8da58a980h,085f45dcf565afae8h
 dq 0b2be1ea0cc897167h,07836d5ddeeec3204h,07316d53708fdc1e2h,0a3f0e2e5ba3bdc5eh,0073536904f8ab5e8h,0a6678d32dd16ea4fh,0383e9db3fb54ca84h,0f0d0700a478d6e11h
 dq 0aae9a3dfb1b936aah,01a6d5d461bd6ffech,063b748030621f4bah,013ece29c709a0f28h,07ed97e1a74935780h,05476b7e5f38e393ch,07fe8dd09528f4bc4h,0e7a3f7f2efcc3ff3h
 dq 026bfb6f5d9159e0fh,0874096024a87f84ch,002a22387d17574d1h,05ec9caf4b1d2b5dah,0b78ae5cc5ed35169h,0e780fb0be9fea0dfh,0324e2957777e8fb5h,0573e04c69351c10bh
 dq 05f15507fdc51625fh,0d76054bb64d0088bh,0ad742ac601739afah,010d55c7accf5862eh,00e803952e6b6bf03h,035a597ef233bea99h,05e552c8c9bb71a70h,0562372329948d164h
 dq 03607f128f25a66bch,026f53702a32b5296h,02cf5442c2cebf107h,06457f2c5f8ebde5ah,0a64173c80e325352h,067cefe2bd5150209h,05fad77c66d70c590h,0d379a3e9d23f4800h
 dq 00ed4f4430cbf7f79h,0e3b0ee4893562a9eh,08ff045f018d07951h,057b25c12080ec3dch,0242d5521706148cah,0e97ccb83f1854020h,0d77bf4d4bb5bc271h,0c10b4c42f851d614h
 dq 06822346eab630afch,0427fe88341d0dd6ch,05feb5453e70c436dh,0adb136ec7ec16107h,0b96ccfca4cc7b094h,0081021c4b399032ch,0b41ca0e21b22644eh,06b71c54be783a1adh
 dq 0c41c811880d687b6h,0bdab7f1e164cb706h,0436a36557fe7a4f7h,06dde3cd105ad45bbh,08bb28596ab71b339h,07801cb885df06775h,0f8c80d28be933579h,08a94af07a5edd996h
 dq 0749eca9a6b59f2e3h,025dc70aff65eaf09h,0c5b267966e3e36ffh,082dcf7e7b8e57817h,05f7129fea3c5c1f3h,0311f4282aaa51e24h,0792d92c2b58b1772h,040ee49f6b4c1e5e4h
 dq 0ae18cf637d7eeeeah,0f73bcd204688cfe4h,0361bd8ca4aa7af63h,031a52f782c013ea0h,04ff0e7b71e1ff9d0h,0bb89434651da84dah,05fb037348af23fd5h,061c0790c8dc336c7h
 dq 0332dd400c6d17528h,0fa72745b37d3606ah,07a335d74ef7543a1h,0868a160a572c7de1h,044f5371524ef6abeh,0000d4889aff6e925h,09786caf6e4f84b2ch,04b7654cad54a5982h
 dq 012fca94d68907877h,0483cbd3a8252c71ah,0692b9a27300359d7h,0ed3ca7cf44756c93h,00f47429cf22f0457h,02bdcc66d57fa8548h,088ddd64d06d35ee3h,0ca9914a550576d54h
 dq 0fabe5ce8a16de7b5h,059a77e7d75ca38f4h,0576c0e66ebffb947h,03fd751df7a9f488dh,02c447fb104ca0b55h,0570a14287d9952b0h,005edd23b1ca0b429h,0d58bd3f9ce7c2cc4h
 dq 0751deb357ff1ddcbh,08186a511ef51af5bh,072ad9ad05b054074h,05ca4f3706b283731h,025e19da79c7c972eh,0e88c8f43855c6a1ah,05b48c553ce2120adh,0ab93152eda1eb422h
 dq 09b689ab9095bc842h,04aeaf5792a829d9ch,09f3b7c00cbca10c4h,0c23ac44d4b6b3bd2h,09a4e5241ff3a7967h,05e09655ae318eb4ah,0ba30e31be179b411h,0a411749337a48faah
 dq 05d1538345e58b2edh,09f2c719a5d012bf2h,0c28712944a277edfh,01550610ea587e572h,0048fc63eb2517134h,03f22a9318dbef1a2h,0dc71aba681e25c08h,0354d3b72bd563df7h
 dq 031ceac92db04f34ch,0b1cb8064271b2714h,0fec7eaf823b252aeh,03d2481a6af2ba107h,029e38eca030f1249h,07e9185ef8ffedccbh,050a3ee00cf0e8effh,06ba4729c81eb6043h
 dq 0acbc0dce3ab363e5h,0b013feb4d938a461h,094b44754afe91c53h,0c44162938cfb169ch,0220ba8cc9cd6fbb1h,08daee4e1964141f6h,08f49e94834681a9ch,0a7ef3f9880317a74h
 dq 031a356f223258b26h,0202cde64493fa1e8h,0effb11813c4a6686h,0c27d35faabf78514h,074367b93581468fah,08f234c8933c62d67h,0e74338bd48e89cbbh,014fde9d51f80304bh
 dq 09b721267fa3b62f0h,0cb7d7c0ab346fba4h,0c0095f346b0a2f0ah,07c5760489a784546h,092b1236d90bfa051h,0e91333b43555ef22h,00cf1385a569bd652h,091c11b304ee0bbb7h
 dq 01fe63f62918aad6ah,0ea69fbb4ac0c2c1eh,06604fc1fcc901455h,0b1ff45c177fbc042h,0d908ebcdfae25518h,020b0bda5d19f2d67h,0447339f9708747b7h,09e3cf425b20dfd32h
 dq 049f85a75cf4cdffeh,002312e6393945274h,0438391f5abd29c35h,055ea381f7300cf45h,0ca417670e756d7e1h,0e85522ed99eedb1ah,01c853fb22b336c90h,062161d9a7b750f7eh
 dq 0e768066a4eebd72dh,0daa0d5ef830ca723h,082761c5c1ca2c3c2h,0f1afe275cce6a860h,0dd2dd15af2c70656h,0fda78e1c29ca58d3h,0f2e5b5204020773ah,03653119a3e2b819ch
 dq 045f1e19ff8f70b9fh,012c830b3b5f93bc2h,0dae1b0a902ca95ech,0e43b0a3612ed3e6eh,0e9b123a5ead09d6dh,03b919c5fc9300c7dh,0f408c885ea57b7eah,0d7e9fe107994c478h
 dq 0000079eee6309719h,0824993ae74256f00h,0e0203182363d7e61h,000f9540d6a64845eh,0f3a234b76e126f39h,002ddd79ae8044391h,07d6bb9c890a291dch,0feee21f1bf0a432fh
 dq 021091079ab34cb8eh,0024c5e700d6095beh,00d947b46dfe1c193h,0736290b9e6f20e49h,01cb774064c319b99h,021c82e40261dcfabh,076c09a666cbaa519h,00e8f82836072e8d5h
 dq 07d13d30dfce0a5fch,08e616b5a99e707ech,09776ea904e774982h,07ae864511e1da174h,0f8e158bb129bc4c6h,0b010f44796d47b1ch,0cd10724e838feedah,0e026688c38e82510h
 dq 00a8e93decd0dc5b1h,006fdb92062a05863h,01bb4969b91eb0c65h,06c6c8674abf3adb6h,0a155ecc2f1edbd45h,090dd64e4a92961ebh,0e3b371583ebed5a2h,08ce3c5ead62357bfh
 dq 0795d21fab38dd808h,0154c4946571da2cbh,07059cfb9e360fba1h,0be9d9110ce6e80bah,0d463b7c38c8c0dadh,05366c9164c78062fh,0f09dae484ec98164h,003fba0be8fd2dfbeh
 dq 0899bd2c451200cebh,08d7b872ab8c17370h,096d04616a31023abh,0b439262fa4a37f86h,0f3f13017ed9ba0bfh,0906223530a609b3eh,0736931687c0e71c1h,07ece3b17d52196c2h
 dq 05c1fcb116f16551ch,0b6a5c8aac0119389h,010a449f518b3ad98h,069afb11a8da63776h,0a65d2c375ff504c7h,091df6cf137b03bb6h,096be0fb24179747eh,056b4c81929101a07h
 dq 0fb2cc470e7e764c6h,034428a8fa18685f0h,00c448e039ce13b55h,034d3d71862fee30eh,06645bcad535f8b1eh,0f8fec5259716f015h,0464301503f97ddf5h,0afeb2043f8cd215eh
 dq 03c5abdaca01e987fh,0735f01ef7ab9fbbeh,0d4afe73d4a951fbch,09aa0fbf829a25c07h,000c54cd8ac9230f5h,0a6f198ac85a3a803h,09ecb0941db246062h,09160f83813b69ebah
 dq 0af50a90dda0ad8c5h,0d28812ba963f7df3h,06c8a5d49a23ae9f3h,02e86a35a514ca363h,05f0bdee2baec4632h,04fa52b29f4c190b3h,0fab781e96b161ec4h,0a2190e218f4b80f6h
 dq 008700293fb5cc2b9h,071952051405ba13bh,0dd9511bc5088cf14h,0222c396ddbc6028dh,058fd0bda6ba260d2h,0b337aaa296e0f53bh,0f33544129d28e45ah,051ee6f4ded5914f8h
 dq 01294ac1aa731d4afh,06383727562c54fc3h,0379d8eb6ff7920edh,002eefa0021401573h,054684fca4844dbc8h,06d6f552c4a9faadfh,0ff002587be939f53h,03b8feb47cbd31423h
 dq 00592d7216aae1832h,0f9185d40188a12bbh,0ee37b8933f3a7846h,09e7ffa8a27839243h,072cc99bf435fcb63h,07fb0439d4e9cfa48h,092a795bbd0ed651ah,062778e6d175452cch
 dq 0f148daffb05479c7h,0b762799da2ee4d22h,04eb72ba4415e57d4h,0028334e61a1d8839h,0558219e18f66cf2eh,02c0c142691268200h,0693df244261226e9h,06d7686820db220c6h
 dq 030f2bfff0c70a737h,0381027837982644ch,0b1d9c09515ad6796h,0ac90677bae2a2baeh,0579712a06bb8aa41h,0641530f8411d56efh,0c9594e0185a0b668h,0f8fe50d294d46632h
 dq 0837758fc45352a4bh,089848fc398d4fe0ah,0f043da76c6d456f8h,04da3dff57cb2ee5ch,025cb8a2514adb993h,05f387d5b507c967eh,02f3c1cd3fc72cdffh,03b1ae7e68756dcf7h
 dq 0ce75d9a6407c0e81h,0d2d979db38c4e092h,03534f8c745b6c1afh,0976e537331eb7243h,0df29fa82f7091b65h,0a05322730129ff62h,09758c0919c36a100h,0a6aa55873c0ac098h
 dq 0587f2fe0a45eab5dh,0649eea9eebaf0d11h,0d367ee8d488e4f8ah,06434acd590d119a4h,0c6f70a5e503a7bfbh,075a4001ce967493fh,0c77022fd063b0278h,0334345fef531a620h
 dq 07cec0173b507e39eh,07ad1bad80c37d166h,0576a128eafb86094h,0616cd17aa8ec3457h,01166af82b5bae0fbh,07b61949ba2db4d6ah,0320ae3182e290d38h,0606a2ea1a769e241h
 dq 0e08fa1a4fb8dbd2bh,08cdc1acc061c809fh,02f7c10fdb8357fach,004f0b8d2bb8d36b5h,0e34f29be8e03aedeh,0b6e63e493f8d1933h,0137cc5055fd67b4bh,0ac0da3739a0bc5f9h
 dq 0da7cfd77a2385794h,00ca199d077aa1321h,012e0f35d108eb36dh,06d23038530fc6c64h,036185ea50675b1a4h,0bf6dcd5d1ae4c2e8h,06d46b791312c5165h,008a28baad1795784h
 dq 03de16422887eb466h,01ec6659986576300h,05714c758a345bf90h,08f10535ef989a80ah,0a990fe1c08a7c8b4h,03c407ea6704df856h,0940c9704ba0f7d9eh,04cad44f47c0f3ba4h
 dq 03b6d63a81953cb1dh,05737cdf1501d103bh,0110504ca25789638h,0484b5e28a30e6b3ah,07f2a6830fa7c03adh,0469b3a04cf005989h,0ad3851d5efb033dch,038d0687d0422e984h
 dq 065a017a67d38f68ch,05229d33fa8580da3h,0a484ee1b6476f86fh,0bae8eb867a6d9f35h,001622859ebecbbb8h,069bdce7ddc54b8a6h,091c954791a44d741h,04b08dba035caaa48h
 dq 020cd428e2b43c550h,0173b0d3f88a47fbah,0fc734cbcfda47f8bh,05aedd87b9ecfd036h,077818371fe4ff874h,09cc880bdee305e6ah,0ab2770b9b08440f8h,0d2aabd9a3a989ae2h
 dq 0c1fcae6512d2a2f3h,03a1b949b3a64cbebh,047f7f7cbc7f11e2dh,0707c5f232b3c6205h,0254e45e6a85be95ah,09c309c981eb7fe07h,006c7730070fb2be7h,0edc8fab17bcf45dbh
 dq 0f27979ba47056c70h,0508f1ca2fc599d13h,02faf8fbe6026bf16h,0bb0ad49d31fe6d95h,0e02b0e7bd2598916h,0064866b4277d0cdfh,0e4a5f2d29f161675h,0e0848d0e1c2e27b4h
 dq 01d4a8120bc580f46h,0807dc4b2a53ed6f5h,0a49375d88de04a36h,09beeeb2b3334499ah,0b9005909b82f2243h,0f6d74cc9a0df6f28h,0e6508f164f466e27h,0f0d7e901ff5b2ba2h
 dq 0b9235e900fcf33e9h,0f566068c6e4df80eh,0848b0c5c81cc4985h,0646d062a1148c81dh,070b01d7783e44b60h,00b5c7760d8092657h,00b433516e0336481h,04a598f65993e3760h
 dq 0fa1c4511330d0000h,023743e05326adb33h,01b4af9cb344e042dh,0ba69e97f00cee919h,081065660dd56bb53h,05e55d27c173d165dh,00ab04e75b69ea367h,08d01b7848d3028d1h
 dq 070ddba7f044c0986h,059474d4e2926cfd7h,0dbbe22c3e8b7cd07h,0560e93382a304bc9h,06a9db9b2a0d3c4ebh,0274082467c5cf9a5h,033a8751acf9406e8h,0d06d92cdeab307bch
 dq 0f9e3ae51b2a632ceh,0fb3c91507db87426h,05581b4f561ff0854h,0e90d8a43f34941f7h,0223d1b5ec5e60ec4h,059bf56f8b9a61dc5h,0a3bfc6a98347c14ch,0f97503b7655f639dh
 dq 01a65eeca89ba07a2h,01fd099f9f6876132h,0204aaaad4d4c729ah,0f78b23ea651c9b8ah,047d34d0776879b0bh,0da8972e8f14b81b3h,02a2766ff7be798e2h,02aba9fe87d902b15h
 dq 0d1b3cea4d442b846h,0938e1dea3ff0df91h,031eead57b1ab6e24h,0dc1c408e9e1d1904h,0b199c06ddf1e819bh,0d78998a86ca81581h,0712adf8ce9abd5bch,0dd94ae7a215d980ah
 dq 0b4759b10f6bf8a5bh,0b4d7056a81999e84h,0ba7a644fc63c6160h,01b098f205c874a56h,0aeec1baf5157c9b9h,008ec1bff09b9d8d2h,0847ff929da145618h,060ae0184d197391eh
 dq 0645047feb60fc1d4h,042ad3713f315d691h,052ac710ed8c6fc53h,0027cbd1ee4c344f6h,03c039c8cb54fdd12h,03164ae76641532f2h,04b4266d4c1725a0dh,037c25f2aae60b176h
 dq 0da4564f726d2c000h,045e125f78b9dafd6h,027241e2a3121226bh,062e4b853305e6c35h,0457963475f0ebe66h,0db7b28a89e71a287h,093fcfaaaa6813bf3h,0a4b4f4560a76a231h
 dq 0e84236ae99f3fccah,0ca38b9e0e0c3f308h,055a49c0ef15603a1h,0949c322b28726e79h,0debd3c3105b7bf69h,07d7cae6299fecebbh,0f1e8cc69f3149f81h,03b9456175184b146h
 dq 0e7358ee37a334007h,06d5372b00c07eae8h,0b0c97a1589228e10h,03d49372f19c5e7e6h,0a794fef4879fea1bh,0850f58ef68d458e9h,008ccf32498fd5feah,02c9d2122a31d55bdh
 dq 0a36aab2af3177ddbh,01fbe03f3df6bab04h,0c6dedc5711203e5bh,00a8713ef908b4aa1h,0079d8a522ecca35ah,0b8d7c7b81b5caddfh,071ab8d6c902de375h,06f23fe6e32c0efa1h
 dq 0412543648da728d3h,08e395c0def1bd037h,0f9501af2dd2a6629h,0290a2bddb6c3a2bch,02ba70d25b3d61e56h,035483c4e43042674h,0c9323d4877ec798bh,0087331047e9132b0h
 dq 06f8f7d91b679fb79h,0c039dec282a6ce2ah,0b3be73abea7de307h,0c05fe3a5d06d4dbfh,0020baf2ae7ca6709h,096039f5141cc6e4eh,03220d281da3a8365h,054847474709b7fcah
 dq 0aba797a4beaf8d00h,0cf34f66818ad9a78h,0448d4e927c2f0386h,0e0ee7f4a14585cc6h,06744c6ff57c4a028h,03c006c4de096e6bah,0382f73efe8fd459fh,0b689c2665fe5e5ech
 dq 0ad7a7d1c05df1126h,0e909ccb23360fb11h,0b564174c1053c211h,0cc05b038530d702ah,019b2dbc7c172b8d8h,00d345ae9fc38071bh,00a09317dcfa69af8h,02deb41101bb501ddh
 dq 03b313c9851a1b5a0h,0a6a973fdcb34ca41h,0fe20abce93a28983h,029cf4f7fa0cba21ch,058dda07ab35dfa14h,0ffe8610dfc4b7c10h,02b495dc3423ab1cfh,0c033e6c2425192a0h
 dq 0d4d021f17e63cd9ch,06397a3cbe5f4f726h,0b04f5bae9f645037h,0806a9582b583db67h,070c72f961ae2ad6bh,0519ad8d33964598ch,03ae6a60af9b67584h,025e39a02334abd55h
 dq 0fde56cf69b80faddh,0545f90222528b798h,03355781b5ff0c534h,0d3a91b3cfe3c3f70h,0aa89ef0bd4c2391ch,0af8851ce16ca698fh,067732b22fa191166h,0b99e2ee5a015debch
 dq 0fb896eed23ac6a2ah,076d7b88ce0b451eeh,0966c3d068db293a2h,07312c4072d1cd508h,00e9d20f6e3323c2ah,072475be7f323a00dh,0aa07c21589d412ebh,0efef766b42e345c6h
 dq 0da436321cbc6fe16h,0ed4aa4289de6c2c1h,0d0349ba941e29f45h,00819b620d81bf34eh,04a994c3fa3817932h,040a3436fbb6ea7a6h,00e43b1a9c30256cah,0076ceb55f08735c7h
 dq 00a22efe3ea7e99d7h,07de294050e3fa320h,077df3b5028fa8c7fh,0fbaa053c778cb817h,0be9683caf4bf849bh,068cf5e81f33cd0b3h,0ee46746fcca6598dh,0edecc86a0bd280fbh
 dq 090c6e0c170f99353h,0fcfdd76082b3ca19h,0c40e1d200bee3c48h,01803e70be82f417bh,076892c24df251267h,0a9d66d3cf7f4eb57h,0a8bab88a341e6285h,0efea6a2352156ba4h
 dq 03b0c75fdaea4484eh,0a54df85f32672287h,0cd64d2197f167ba1h,07d7cbedf3e971ee9h,08e8c1421a9c476a3h,0d4ff666b8b775ca6h,00db4fde43e8c6b76h,046b9077ad4b3e7fdh
 dq 0e58ba5edbe81f406h,06cd84676e2098547h,090f7410dff614199h,0661360944d4fe376h,0750ea2d65b91aaefh,04984e7c9336999b6h,0a4ff5e0213d88c07h,0de5f2a33c941e7bah
 dq 0d9394ce3ff93a377h,0bd737569516db4f7h,0b128899f0219289fh,06432914796550923h,0a0d90df7fa389250h,0b0931aef2f38df54h,029bf0e813baf6fa2h,0e6449fed9101cc35h
 dq 0213027ca5168ef22h,0548374555ca3a94ah,038fdd5d04c5d491ah,0e88b48ee7de3d96fh,0ae62bfc4f2cfc9dbh,01bb712aa2da51b59h,00a4e8f16689f0325h,06d0a9b22486b50ceh
 dq 03ef893401e4ed904h,0b96714f5f876222fh,09c00d73ec488316bh,0d4c12d9fd45cd5dbh,0ba013a1488f68271h,03126029d6cfbc3c1h,062c198ca9c60f88fh,0d7183b4c5d954500h
 dq 0319907f29d93b7ffh,00bfb9dd0fc678aedh,0968d294a16c792afh,0cf8f9a786a3a7aach,0641f1e5c44da8c52h,09c02cc265114ca8ch,0936de70d56a9b76ah,061cc5685894391c0h
 dq 0dedf71928bf8f488h,06221bcf437c7e61ch,03eefc240b3e0ac49h,0b9aed8adbae41752h,07f9d9385eac4c0fdh,070b2745c2fd4d3a9h,0712cf77e81a54278h,0cfca6a940f66a1fbh
 dq 0fc564f122f9ecf45h,0bf0155309e9dd5cch,01d88732c3cb3feech,020302ed0db6b12edh,08ad1a3e7b4dce890h,06b347e0000bdbc3eh,065d2608e07623e3dh,0c9ffd674e450ef4ah
 dq 06abfefb122f76b7ah,0a25358d0a2fd0051h,0a03b6c958ef023dah,04140c574ff644aedh,0922e939bf412db2ah,0c8b42da5d78faf13h,0caa6516057a53ff6h,07b787b281c4d793bh
 dq 00c836dcfb63bdcafh,0575fd00657d75457h,0e87714b80db09497h,04f9765135a8d8c6ah,054fd3039dad9337ch,066a999da56619cd7h,002d3a51e9a86f05fh,017074d8cdbfb357ch
 dq 0c8543bcf11f5cb71h,0a3e952804ecd9654h,0594d62190051b14eh,0df17fe732ec1cf91h,02617d3489d2eb988h,00846cd67f32bfba3h,0779ecd3d09ac824dh,0fdc6c2544e3b54bch
 dq 066eb7f0cfb4aca78h,08e1fae7d665eeb5dh,0a01dc45744085d76h,0e42b3c16fe48c3e0h,081d561c441b2af7dh,0abf835d6767c58c7h,0a1234c6a8955bce8h,09adfc3995632ed9ch
 dq 06b80b4e40d14fdb9h,018de59fa66f39b3eh,011886748b401589ch,0e94e3e36896c9079h,02ddce61958294e6ah,02ef41ca3d878a3d4h,0727d76c1caea4294h,0ad071c515c2770f1h
 dq 0c0591c56102c11b8h,013a10c7da1a49e2fh,08e672a8eb13bc427h,05355898e324f2cddh,0c5df59bef796b61dh,0a1f9740d4184ad56h,002d5ee50d639e627h,00c4727d8d4c53d4eh
 dq 09c18744b6f00304eh,0a65e681653351044h,09f4c9da312e65cf8h,0fb3f9f7a710ffe03h,0ffe5397e74caec75h,01cfd5032b101abcch,05e7d9583fcaf39d6h,0f6f928227aa0320eh
 dq 06d8083fddfea9196h,0d6385b5b227bf951h,086cd5ffec68d61e3h,0a568ea3470dbe554h,018be509b2aa209efh,0f9c7fcfb63f5a809h,0967d369badffb4bah,04b6c7d80ce52cb64h
 dq 01c1994055742a3b6h,0ee802e78b927f2dch,0783819d729c25eb9h,080721a8d9300962ch,022c9e749a35bda49h,0e38b81e22a87d850h,0b01244381c1ae5b8h,05238cd48463beb43h
 dq 026b85380c13164dch,02edc936d8bfcdde8h,06f3e3f6851656aa5h,02cd27ef374475f16h,0928a83e45d8aa2ebh,0e49ad8fdbca82ebch,09970899ef928e62ch,0d3b6963de1174a04h
 dq 0b4fa67c0ff2eb0d9h,024c22c84755d1aedh,0a124e3b0754bd458h,018743ae36223285ch,0182f1ece0b93bf67h,0da4b76e6fa3df281h,08d8f50b6e2c41ab6h,0352faf32d673406dh
 dq 02986a34fa08ff061h,0df074ad114c1ef09h,03805372848598598h,04be96126b16fcaech,07c895f5971b61268h,098f3dd61234948e5h,0acccbd3a9e615372h,046b1543f4ed77105h
 dq 01530394a4abc96a6h,02c0536e6abdcfd7fh,0c4793d40ae3c77c2h,0920938583259470ch,0ed814bebdc1507dch,0218cc2e65e9a7afch,06fc7fd96327b27a5h,0205bc72f4552b3a5h
 dq 0b0e444cdd32d9082h,0e830ab9b588101cch,0a5d4a17b2b960bfbh,0c68e388b8e12d19dh,099f6c855ee46c6c5h,0b1b32d9905c459cfh,03b34fda9f1a279efh,0df539a1ad6a75334h
 dq 0bf344fb30e0a2200h,01e05657e3ea67f36h,0a8c46f9cb6afb482h,086287e1b119301b8h,06893ba83910e7fe0h,08953c8cee64722f0h,06f02dc540ae9e73dh,0c9ea38b426e20110h
 dq 0977c8bca3781eb3eh,090dfcaa019b9f125h,08b081c1ad50e6fbbh,0ea4716cd503bb585h,0dd41d7f652c42a89h,0799f196f329ae003h,0c42187bab75ac3a3h,07683e6a5647b4952h
 dq 018b97ec323d904efh,0abad99beb8af1e22h,02fe74b77d6d46700h,0092470c0cdfe1e07h,08dfa85397720fde7h,002d6b34520697e17h,0ea393f37c5c810e0h,031ceb7938a28cba7h
 dq 0c7b455033a492296h,07a3e885864cb7556h,0cf164bc3b8ff2947h,084b3ef3f9674be99h,01806bfc04a458703h,06f9fa6a1490b921ch,0321574fefe1c82ach,067bdfb5f1fb15279h
 dq 016fa3baff119eb71h,07f74db27f01f487ah,0b7d3cc15715716cah,0178925e7e34f440bh,0276c04a93970b93ah,02827eace2acda4a8h,0ae4e6ff3573e078fh,01e58b797f858eb97h
 dq 09232e467517d710eh,095141c8f1bf7e203h,0cdba814d588fd454h,0c5a26c9e67f35f7eh,0fbe80b2b927ca88eh,0be22115f87c22c06h,0d09504d80159a215h,05c8ecab21862e447h
 dq 00d96840eaa058a2ah,03e68f2739e3fe58dh,01232c7fcc82362d0h,05df224f2634421bdh,0b09a83a3837a737bh,090faec0212143199h,0694c8b40075facbch,0ce4065da0e083a64h
 dq 058a526fa494e61cch,0e0f513225b7706e4h,0b8b51ed10dc0d7beh,02f600ebcb5d342b4h,0e5434369babcdab4h,0201c493b28d709a9h,03243c137587fb151h,001df17fdb2456b2fh
 dq 05d3922210fc1a7a5h,0041226927f39b58ah,09befc80845bef121h,0bf9d34f59c813685h,04849ab291bf587dah,02c92405b9344825fh,0aa88945fc443d76ah,08939abb414c4cf58h
 dq 0b15461908831b32fh,00b145b3977979eb1h,09107ba13e00a389ah,0c4d109a18f32db61h,0f0eee6dc3d537e82h,063f0420e44883357h,0b8a585fc86dba58ah,07b8ca0243d5b1082h
 dq 05bc76ef23a683b77h,0cae850e370d211dah,0309ffbbb6519c110h,035bc95ce789f2a56h,03b3cf296ca47ed08h,010f11c3aef84d64dh,0ec1e75085b49056ah,00e7145a20e63b8d1h
 dq 0c0a1312814db08beh,003aaca060739ce79h,01a6e6d8da1af0a3ah,0b41ad353d4024b7fh,0ac2f99de7bb47ed2h,0c094812586a7fa3dh,0d2c46160f5598483h,0a35aa48f61be8c3bh
 dq 00d83c4daafce27e6h,0120f9a73984fa08ch,0d03c65d8c93455b1h,0fcfcc60ed8a91d1ah,0c326d0cfde041017h,092c993fbaceeb146h,06fc5057dd404814ah,02baf0e660ac6bb53h
 dq 0f6023e50650c8666h,039bcecc5988af954h,02d615d018c784a5ch,07d08182c0f9b3d83h,03c506a6259e8fcb4h,06fb1b820fad7a23dh,051f0704f59757bc0h,006f653d68ec71659h
 dq 011ef14642fb4f72fh,0b53c6adc38d4b939h,0d966c6fc5f9f829fh,0748277faa26dd723h,01d81b8c534e8c0e8h,0bfd67712ebe3cad9h,00000a988993614a2h,025eee7478ac77501h
 dq 07f203336385009d1h,0cfb62f5b76c577f3h,01366092a559b0bbdh,0dd19084982213640h,0ab1a36f9cd205fc2h,079456809edd95e22h,045e303c1ad76f3aeh,0ef258641f665c5f0h
 dq 0ccec71368faca265h,08773b29bceaa5031h,0b5034217cffb4bcch,0044fe108973deb72h,05c8cb3e04d918142h,00e028d719af9447dh,025ab66d1ec6695d3h,0cb4129a15d95acfah
 dq 0192c42268c79dd9bh,07d42f48f42978098h,0d3928c2b31d0c12bh,0defffea53bafc000h,0b1d4d29e459eedc7h,030312576cad084a2h,0a000260436eda098h,0632ac2e47c9e7ab8h
 dq 0e0b6a8df0cf6271eh,02edf5e2c38c86392h,07b9596d914fd31ech,0f7ad226b21cbd67ah,078f3b51fbf18c9cfh,0436f747e0e7b2d32h,078b1ce5b5022a4a3h,08f54406721a99ef5h
 dq 0c32a0d2bdbb4746dh,01eb52f076640d712h,05da3c5fecd53f18dh,03de285967edc672bh,0b8eb89f97e21d43fh,0334f65d16cbd9f30h,052785d27e404f66bh,0b08d57eb6c28b9bch
 dq 07d6351853dd4f6e6h,090cabe65bb99c8eah,0f7c1d9e18db86656h,06d66be3830173392h,0fb8d608722332544h,096371c88343da26ch,0e4425eefbc79851eh,0bc175b3ae77518e0h
 dq 0270318043327e26bh,0458a400dbb2f8866h,0f6e18df8a796b906h,0973732f5913706fbh,0703e81fbad0612f0h,04c363bc3caa35ba6h,025a0c1e814ee884ah,07a3867e03034c3ech
 dq 06177fb3f7caab1a3h,03894dc6e1de3ac16h,024b94907a5155051h,0fe9ae82da78944c6h,066830ecb55964955h,05536e5160f8ec2d0h,05079b2243821919bh,0ec93a359b14fc84bh
 dq 0fe70ee2b3f9c7faah,0981d36efc4ce2badh,05f22a87f76458437h,0f5ef0e329a9e8094h,04a64510fa634a4ceh,048179cbebc2bd8ach,0820da98c34f222f5h,0496f0deb7d7010cah
 dq 0101373141f47a76bh,0f710cd18a7a764aah,016121e0434111d31h,05bb7a903d2d98a1ch,0ab5f120170572a5eh,08396eca38917e846h,0e6296d7f756b6bbah,0f9ba6f93af91bb83h
 dq 04007e37e47ef7a53h,00568f9eef5000eb3h,0340773602c934fbbh,035abc23310300650h,0c85ff2b327aacec7h,0c493cd33b47d41e4h,0e2ad457ed050c984h,0d995d0af05d4b8d4h
 dq 0763a5e8fd78cc40eh,00a075116ba58d0cch,0164ed1b6efb0fa9bh,0b7cfe0fa065cd643h,0170e9f0947fbfccfh,026732880303333ach,0b9ff3fb7d4d7f17ch,0a575b1220fb0fde0h
 dq 0f8930d73093c3107h,0c879acc018b83024h,05e43fde5a61c96c8h,0cd70f86f1151d52fh,0638bd7afe23362ddh,00585f2425bfaf036h,0e5661a29b626a126h,06732ec6b1315d818h
 dq 09de126f7c92fd7e7h,0cde9c692027dbe1ch,037963a4c371ab69dh,0a7614b79543bcb35h,04628ca5e90f8df5eh,0407fbdfbd38b7b8fh,0c5cbc6dfc940118bh,0281ad79735c403a2h
 dq 0be44a5a722898ba5h,0a32e36a327d4947bh,0b97316f76368f9f0h,0ee12816afc93cca7h,02a1156eb173f004dh,0916a8fab99a8c112h,0a3e6b356f547bc67h,08aa6fd1a2da5892fh
 dq 0e78ed693c103084ah,0a72dd0a00975b770h,099d590b65689c2f1h,07337baa29917e068h,035c8e9db8a51489ch,0b77c92eae4904d26h,08b364765563da5b9h,0c1f08f62649461e3h
 dq 0c6d14d93c924534eh,0bdce3bc6e1c81d64h,0df4f743d4729a9c7h,02a60c8c68b4fe2fbh,07ed5c4145f0c19a4h,0d365b41a61c518d5h,09c8594674db16d70h,04015418a5337062dh
 dq 02dd8dc915b2d20b5h,0ecd74c73e0fb4850h,08d8dfcd6f24fce50h,00396686cfbabf089h,0ae99f1f397b2bb42h,07876628754f65797h,0d625ea6dee455de7h,015a54cdef7cf8386h
 dq 09ae50dfb633de861h,06332198c9ccd2f5dh,0c77fe1a30b8fe2e2h,04494ef1bf7962ec5h,06079e80ee7143e72h,09ca5396125013affh,041ccec86395f4097h,055101fd00c507c13h
 dq 0bf52c3c01683f469h,04c6606b01c07cd8ah,01572ca39266b4c63h,07e43539f2b1919a7h,0c613f7ed75cdc2f7h,0692d3a1a96d6e3c6h,07aa9303d187b0580h,0681ac9a281f6cd3dh
 dq 0e8d9494838acac55h,0f963d6ed569d5331h,03e51bbf52073be75h,0577b6f29c97419fah,06b79fb6cb664e5bch,0475de82f030d42e8h,064a23c448dcdd474h,08f8113c9b5cbd4b5h
 dq 0ca1bce76f7095b06h,0b9c0687caf6b6ff2h,02924556541006354h,05b108b2fb8ad671fh,032fba111da9c1cc8h,0ab58e867028aeeabh,0ff852d7cb2b88e88h,0b1c488fb8fc2ed40h
 dq 0d038777e724fdf8bh,0e9f8071d276f3a4dh,016472b2748f80b36h,06baf21e35c169fa5h,0959831054d6fd998h,035057a77910fd651h,0513df5b95f4dcff4h,0ebecbade4c06067eh
 dq 0b0d5c013d7ac9b45h,0787fa1e7ba5f05dah,05a8b1dca065dbb36h,05cfec286d79b3270h,0c1702339c62d9594h,039bf90a143813709h,0834a004749dcc5b5h,05fbfe480c33d0a35h
 dq 07a74e97349cc5070h,089001209d0ff054ah,0bb7f57ac1cb39937h,0017627725af21e6bh,0b3dcd0392d5b19beh,06796ae2f8a9598a0h,0589e9506e548d932h,0ec41d0cf6131370fh
 dq 0fd83e1ac091b4cc2h,08e3e0e5e2c34db62h,044d21fb9fd4407dfh,0db94c0dc98be113ch,025f795018951759dh,0562d05c1bab7fbd4h,09369a44ec3a31ffbh,0d29dd259e15762dfh
 dq 00375b1408c2fd7d0h,0e909105dcf2c6214h,0f6bf6ec7543b29a5h,024909337d049a5ach,0bcf4c4b1077b3daah,06b4fc2bd90edae50h,069280fedeffc5f44h,0036347f86fe7ae0ch
 dq 0c0487d610509e1beh,03a617a686aacbc0bh,0e31b7a7202f74497h,03476bb93a3355ccfh,0ad6b29925575c039h,09245e721163bffe0h,0000000c391572e5fh,099e0453955f11700h
 dq 03877f9d6006f3bffh,064d27dfcfc41997eh,08bc1331f097d5ee8h,0fa388b127c672531h,0281533bd15ba32deh,056d1741ab1519124h,039dffefda892df1bh,060afc3378c094c86h
 dq 0fc59f879019204f6h,0371526336ad5682fh,0714c8eba18fb3ebfh,01fa9aacab7713d75h,004425fdcda192034h,0d8bad699cf783d25h,0fc3bb2b97cc8c606h,02b66a8a2926ceabch
 dq 055586f39ea07db13h,03d0134cd3dd96f17h,0a54d276b89549982h,045bbd70c10b1cfd2h,095ae9719283a89d5h,09aa9f1cc1cc4c071h,0b9e35a0462aaeeb1h,04a17439e4b78df70h
 dq 07f756df043c5cc6ch,004f210b54c1d489eh,0de01789804d6ccbdh,0ae2401884ab5486bh,0d004b32aecb78d59h,080e2b518e8fa2040h,0d212bf9a768b30b1h,0b44f81fe8e6f8a5fh
 dq 0104047ea665f1aa2h,0e2dd679750714a21h,0a034e143d9f12038h,00b6e0c66ee59b015h,08b40ca5c343457d4h,04d9169eb7216975eh,0fc32082c2f23839eh,0601498e483e878e9h
 dq 0c1d2b3af197a2435h,0be45c66152bf154ch,01e3e0a0ee2926c5dh,0ba62b9c3d1a8b0a4h,0dfb0e96aeb1ace52h,0d8bb964168abe193h,0cb5925a49649da9ch,0619bc40548ff0c7ch
 dq 07bb7cf25a6ae4bdbh,0d4ea2c43aedee36ah,0a5b4365c9a31b4b3h,037270024ab291b8bh,0c4951d8fda10311ch,0a50e7978793031d8h,003a1a8bc4ec1bd88h,09f00d5cb5cc4aacah
 dq 09511dd50e58863e0h,075f5db1974a18769h,03e9a976b0e32c46eh,0ed91113f74fa4f0fh,0bcfc0348928c63f2h,08b6e17ae0a73fefch,0b2eadc6a3ea04e49h,0fe9d153395bc1f69h
 dq 02e7b2dc8decfc38bh,0b672f13cd08f9fe1h,03f2b2d794154d84bh,07ca540713840eedbh,0c661aaa15f235bceh,07bc854a3ccfdb50dh,0a263a0f7f183d3feh,0948e20bfd0e34551h
 dq 0ff89a553535ad07fh,0327a312dba1cf82eh,07bbaff0daa1e04eeh,0dc1d64cae019ef64h,0d95c8e506ca74ab7h,095247e4c8ab211c2h,090a0eab8f7ac5e53h,0dd7b31e86554c8c4h
 dq 01234651ca6f9e3f2h,07aad443cbbbd89adh,06be64e48e4b7318ch,02881ab80a005a7f1h,02f6e53f2d375070bh,0c7f7551841b6eb0bh,0a35aa5f2805902b3h,0612d336e16b0c502h
 dq 0a7ad1d61df1ae1aeh,010cfcfb39fa600c9h,092684e7d33f7971ch,08e7cee8c70467466h,0cde05f939e841251h,0d63ed20490b08c15h,0fb2a474a412c7649h,07b1038e39e832c01h
 dq 043a47626a2de51f6h,0a4b2cc23b2d227c7h,0d805ccc1a570f45fh,01fe4c809999eeefbh,0e8123dcec953a9fch,098910291be257ec8h,0d2fbf714698bbf22h,06f232bf995233046h
 dq 02984ba33c26d767eh,0018ed7c1d2cceabdh,05aa17658f64ab9ech,0132251851543bba7h,0db5f2f241a3516d4h,0e2045aa38919855dh,0206e99dd76fe71bah,0c744a9584ea7040ch
 dq 0aeb468d9c8dd85eah,0a61d6073a42af166h,033cdf68822d38007h,0f71f3ebdc030a25dh,05b7da63ac57de382h,054acb8271748ea43h,020d103ed67f7cbddh,047016c1247be1cd0h
 dq 0a01b49dbd106d9dah,0fa2d084c3144ec61h,0336afc59655ee49ch,085136ddf24c83ae0h,03328fc5911f2d2bah,0c76e2a9fba911ac1h,09cbb53818dca3c17h,0271317f28d409094h
 dq 012cd4f8a0e35a8f2h,05fd3b3970ea31d0ch,0da191f44b1ec38c8h,0ecf4e29c21badf0eh,064c5f5e5d612c71ch,0e695a74d389c4eefh,08a60c3f0fa45e0ech,00be1750e2c400a3eh
 dq 0ddc0a9ee8b181411h,02a193b214c34a71ch,0af251e3db9ae621fh,0f76ee3d819496adfh,0d98acf17de8b5b10h,0df380d5bdd22322fh,0b9464f968e062444h,09a257d7556f80548h
 dq 089e4e766b270ffach,0087d37921e86cd57h,0d989f1ae756118e2h,0a70cbc7e9494667ah,027dcbd46fe81f735h,04e0c292986578f92h,0edb547f03295ea53h,0909c040fc02d6914h
 dq 0118a5087d83d4c89h,0c190ad99aa727423h,06fa36212dc72f02fh,0fe9682a6029e93c5h,0ef614f245c3b9381h,0dce53c79c8e90f5bh,0b5ed2b0a2d654aefh,025852fa9c496c0c5h
 dq 017a6ffb82576b8fdh,036056fb295b428b7h,0c79d2789f7d18a52h,07642d31b0c3bbc5fh,0a10feb76b57dd11dh,078798144e859b896h,0342eb2cb1444a23ch,09d34308100538bach
 dq 0a3244a12d2423dd3h,0a702845e78638831h,0c1db52944d3b84d7h,05f3832e2ac8d4171h,0a64d3af945f9d1c7h,0ff7a03fe6490d10fh,099cc69b41e272d84h,0aa69dcd987db146dh
 dq 0a229462c11fb0b83h,0e91a8e1e832405b1h,03b5dd4bcc552bb51h,002ed6e40c08184e6h,032c3c01153105c77h,03200d4deb4bff6b2h,02500597b7cea788fh,0c5bdc136776c84eeh
 dq 00a8affff8723628dh,0d60f2a066380a4edh,0ac9b90b24bf4d3f8h,0d3c270a8b8479975h,0a4e54dff1d5fc51bh,0efa97dea7d28619bh,04f28665fa1d8fb5bh,0bff1b6ce90a3114ch
 dq 048ef238c8a5a8be9h,0e6818dfcfcd20054h,0fde26e98a503403eh,06685ee4b5b0c3bbah,0499a4b817176b811h,0a7c7476c1875832bh,0f341f729623f15dfh,09ee88bc14aa0b887h
 dq 0ded4757c7c972d50h,06dd43fc0c3c909bbh,0d07c9ffc4a9e6b2eh,00d956010b8f46f26h,0c3c430bff5b442ech,08b47e0ad5602312eh,0f9b55ccae2b22c5fh,0c02c288902800d59h
 dq 0484b15e60c35ee8ah,0a830d9efdd2ef110h,02e82d0d7f2115e1eh,03c9239d9c4a02482h,01ac3e75369628a2fh,0649e79ba1dd14ea1h,00000000037cc9b07h,0149a5eedeb84c405h
 dq 0f2765bc76fc53ac2h,0c9513ef0229f5e4eh,0d19d7bde880d1325h,00223c9d090539f68h,0b37cf530c7aff20ch,0fb8fba50796b5d50h,015f0d2092066d334h,08302c1400945113dh
 dq 0e5d95bceaf5600b7h,0ba0c6c92cfd26471h,02be14abea2c6358bh,0c76b33c3efaeb076h,07c608ad326850aefh,05b771997e59b88c3h,0546655b7c10d53c5h,0805d7f1ff73e653dh
 dq 0ca775c6e44ac7ad7h,097a09de6857f30adh,0d4a54b0c734a4884h,0080d1c716941a245h,05c8b90fe80a3bb22h,0173c6b5fb80ae385h,07d43d31af2933ed6h,01aaf1fe799a071deh
 dq 0f3793674c9167256h,0e196992c46beef91h,0c968a42567780ebfh,03213dc25806a62a0h,01afb2c750ce5d550h,0ab2071d0c3872951h,0571ba308b5bef453h,07d3091e3a10fd315h
 dq 0bfd93de3fbf117f9h,072ca62d6f75d29b1h,04730a3a578c62390h,03f2c07f70a687e69h,0d6799f30a9146f61h,0837d64f8ae7c5219h,0e6c48f264f7233d1h,01ffddc3f175a09deh
 dq 0f638614df05cbcc8h,051d5363554dcb819h,02338f577d455ad5ah,09c6eb154c1e2901ch,0a98f399ab9d651a4h,074ecef75405f02e2h,0adf4302b5faec61bh,03d8926a8cb8b0007h
 dq 00bc8434d50e2d4fbh,0c8ed113a7607eeb7h,042d380ef4382ec7ch,020920301d0bbfcf2h,0723aeba810c504dfh,06e799d5c689d6f0bh,0be02a496932048dbh,0f9ff740db8f3b10dh
 dq 094d1beff33ab8822h,0ac9ff889b8f6153fh,040c233228cd913f5h,0d44d519b0c6fed51h,0dcc506a45395eccbh,0c2e9f4a2165ee949h,02a6661b20154cb6bh,032230a554de83b4eh
 dq 0555d73100c8777feh,0a60c1518f0220089h,0de62bd9f8a79f3d4h,0ba4c9c4f3dc737c6h,082f49a333d2544f0h,0042bd764d8139bf6h,073c06ee6cefa0980h,04e711de3a8d90d0eh
 dq 01e69ebe5632504fbh,06648cb447e009dd4h,06945732ad9fb9e4fh,075e407941b601586h,0bd1134888e8482fdh,0499af682e9b2186ah,0f934a31942214ba6h,02785358c1f8ebdb6h
 dq 0fd89e154c3025be3h,0e82acc87f7422bf3h,0a0c150c5ee4305dbh,0b502a4e721f21687h,0699b9ed92ecc9c71h,07706acda301326a2h,09e8f194592bc9bd1h,0b75a45a82db9ab2dh
 dq 0eed2f960dadc6415h,028e3e57329130d7ah,03623f85c45096e40h,01872af1b3856d6d3h,0c0081e3782b8629ah,067760204e28b0073h,0fd2fc4739de8ec46h,062f1aa2f6ce58c3ch
 dq 0326650c3ecbb82edh,06f2c1fc040993e31h,05b7bf21fbac99db7h,0c66f7fca53a22819h,08b2fbd7c77f4aba1h,0acb13f68d1e7a8dfh,0c6814aea7849d77ah,0fb2c6d64036729bah
 dq 047e92908d51f46e6h,0907549d7d3b91d1bh,01b5f21bacfc2ad1eh,08a8ea67bf43d675eh,03d87f33dcb902b08h,09b475291d71e721ah,04f953d12dbff358dh,0581829994fa6bf4ah
 dq 0355b79ba5302ae4dh,07bd05497b1397761h,0abce7fa804633536h,0ebf5f2e175e507efh,0f883489b3941aaf8h,0d0f4a2b6a5998e2ah,08cb1be04b8c911f0h,0356ffe079365902dh
 dq 0972a6c1585277229h,03d624360f9eba6b8h,02f0eebece29d7a5fh,0fe0bab082052411ch,01ef0ac222d6fbb20h,00d16379a2c1580b9h,02dce3e0dc3b9a267h,0a5dbc5bfeecc84bch
 dq 0c50db9b41cf931c6h,03d7fa4b14a91333fh,0c5a1d6946ac70753h,0965cc06e05538223h,0589d2653499fef95h,0ffd45bf13fb0517fh,06f75aa2bb8f953ffh,0f94790fefbc5041fh
 dq 0be71a6f5c7cd05cbh,03c12ece8d952e218h,0a32c20ceedf05df2h,00250291002b6b15ch,08de7df91fecad782h,04c27e43283bf7896h,06112ca91b1efd0dah,0e22419acfc411575h
 dq 093989be54a89af1fh,09ce3ed5ad5800271h,06581ac94ee5dc368h,07b86419b5d32b39fh,0b856d8f35674f95eh,05bf2746e6263f14dh,0e37b298607e3ccfeh,0f947de5c2813ed5bh
 dq 0f9416cd84e056802h,0156c6fdf9a0efcefh,0549d72174d63bc9fh,094cf41bd09b4318ah,0350a108e80adbd5dh,0c466f4a9f7ae2cc1h,055d846b239e3e266h,0cf8648a777f58c49h
 dq 05264bc041c324ca8h,0e1c1c03de9eef6cfh,0c99cde6c3a56e2c1h,0c5f8a7578cc81e80h,06d814bd10fe0775eh,0edd478d33e9e3e84h,04d3491e5710b7462h,065615814438aede3h
 dq 058c28fe13167fad4h,08fe7ad808d9041a9h,04f738d3097f2ef43h,09600401b29fc6c7eh,0b2fedd9e2a24f731h,030696d7d9dfc9d87h,022d72750e661303dh,096c61e03bf181922h
 dq 05744fd3272e25855h,0a367633087c6f939h,0e87ebc51448dc104h,018e0a91878a8e4cbh,078b22fc4d9e1ff8ch,0841794f5e58dddd9h,0969606ef0d1a8cfah,0ae1aa8c1f6411aa7h
 dq 069f3dbe0ef7d6eb9h,0ea73cc06f313ae7eh,0440b8409d68bb292h,0b7d4d648ce14866ah,086cf5285100bb798h,0baf2b19e726428f5h,09daad84d866a8e40h,083f5962d6a3b8778h
 dq 005061eb6fe8e9414h,05f3f11f3d44d6eb4h,0d91ef6ca3d9f5b22h,0d4b9e55caf033a96h,05e465c31e01f9468h,09cdf30b4bf27f644h,0cdecd6e4aaad312dh,09ab7de3e51460773h
 dq 0ebe8bda38ff6866eh,0adc12a3ba844e62eh,00ca52e804be57918h,0260b1e61891d58f3h,0c471344f4a04b14eh,0bb0cf32ede2340fbh,0068c60d8da884474h,0fdeed29bd48a571eh
 dq 03259cc7fe5718f9dh,0beed4f844a91c5bbh,0812b0070551fdb2fh,047a4d641077669cdh,0bbe47fdb7a5f556fh,0e48d6ef32a02efaah,0194a461c89e4e290h,0b688769e2ae0d2e8h
 dq 07f842bef7003efb9h,0f330e932dbc6e099h,0599f2d74eeb02949h,00b0900000000b2b5h,0e71f5f113b3da290h,0b2482b0b34c837cch,02dd880e5bbcf7f25h,01d73cac134323224h
 dq 0bd6dda46af90f677h,037bc0cef60acda97h,0a186ab73bdcb9ecch,080fce757bfdbf2f8h,091e127f2dee43bd8h,073c0d19b1e74a5edh,0ca9d480ff851bb59h,0fcd450b2ba458e64h
 dq 07e1b8a69d2231b9dh,033d4cf3b875e0635h,089eb92c0e2dc94f2h,075aa1518ef1b3221h,01c447992be81eaa4h,0cb0f301e0ff9d5f6h,03fc6ea2b9f0a5cf5h,08d375c413f156a8ch
 dq 0ea66e5a53d780646h,07966f6eb1c002e9eh,0ea0f892284054a43h,01c1e9fa41668e9e1h,04388dbda675025efh,025ebad9c76263431h,0060aa672e187c304h,0ab1d72dfd409d565h
 dq 0d75ce9da869c037eh,052d7cacc4d60fe8dh,0cd948f4b442be378h,009d3300a1c26755eh,05aa76bee41593853h,07adf451da6a869c2h,0e6f7732f4bbfd662h,015ba550a2e1d918dh
 dq 04f0c3477fb30b57ch,0498766981cfa776bh,0b2d80ef9710b0476h,0ab8cf7311aa0c3f2h,020c56194c1102a77h,0db43c141fd0a105fh,0097d358940630369h,0182ed05a07017003h
 dq 058f131d0319bd995h,0694bd95ecb5a6178h,00b2cb6f9b33fadb3h,02df4e487b7b9db65h,0ce6cbed56476da06h,044aacd2294650986h,0fce57df93246c820h,0c25871fc24992f6ah
 dq 0d9e1565ce6711159h,0ecbb3b9c652c4d58h,06f107ceef06b0f5eh,0a9b50f453989b8cfh,02467f78831d811a6h,0c687ff4fb1c44101h,01c84e88656b3cf83h,063a6957cc5646ff0h
 dq 0ef8836e5f346746ch,05819b404c7f6c404h,0cf0df50be31f699eh,055e6bfad2de227e8h,02fd587aa26e6545eh,01b6ea869f3834c94h,014f2f83f3d400407h,0759f59915bda8353h
 dq 0333988bce9c10e5dh,0c593e1c1f4268c59h,0e9080b1800b47dbdh,0eb13db183fe69127h,0e14de640bb4ebbedh,0dc06a2379afc7209h,0c08aaf21b769832ah,0e86534db60f1c20ah
 dq 07ca39bb8b3cd3262h,0de72ad8d143c46bfh,093f004f9dec772c7h,07f7eaf03bcf15c92h,07032638291608887h,00c83fa9f395bff42h,0fbede3684931b439h,00a38b3e7ad2fd04dh
 dq 0b04e0ec19891a759h,08d8deffe6973c864h,0a95692144fd78804h,08509dd347c28b398h,0c794978fcea39e7eh,0fd35a81b3930b0e2h,0c31d4527caafce92h,0042876635af2b743h
 dq 056670e51779e3cd0h,0a155c79f096037fbh,0ed71b944807ae582h,0e370feae5abaab76h,01cdb991ca0834c37h,0dc61abe3e4084ba0h,0e82188484199bc67h,057850fcb1dfef70ah
 dq 0ca5431dcfc3ba244h,030c01887cc28d670h,0d0988be802875222h,06eaa2ff39bbcb2fbh,04d624f656132bee2h,06b2c05535fb9ca4eh,09df58f003a76573eh,0165a9c7b34ce3bcfh
 dq 0af2c13eb74e04d99h,092f8cf1aa5c9ac47h,095e09264db73bf83h,0b9d6108d7031c4feh,0f021b2ed0b888258h,0a8bae8a3061a2ef8h,05f1fac10c53cf2a3h,083696fb3b128fe91h
 dq 061a8f1d2a71208f2h,09be947f1355ae595h,0b6d681987d8bb3e0h,0ff56b0a0dd40adfbh,06ef5d5e0d9fd3abfh,0ef35fc14b2080c2bh,03d2d48e9e25864fbh,0944c6142866e7cc4h
 dq 0c88a83eae0ba897bh,086fb3ffd9c4cabc2h,086ffe97216f669c2h,033d62fc11acbdd4fh,0dca7bf194402f011h,0c4a2ce644a578a62h,0513f35268ceb2798h,0d2acb11c51681514h
 dq 0909eb12f417d7a3bh,0e4913eeab1363a6fh,0cd6c0328bbb0e92ch,09d12e5b3819a560ch,01a5014beea0e8900h,07e805ba9518c5e0ah,0c47036eb51f5993dh,0633a5174e365913ah
 dq 018872d35232deb79h,0b499d076626ebf40h,0912fc2d3048296e5h,0a7c39cecb98ed6efh,073021088f1aa8d75h,06dde0954c7e96ba7h,05a96be278074c3a0h,0d753e6baef961b2bh
 dq 01593c0b1531bd1e0h,008a75b2551370b50h,0242b70c00c279823h,0c564b40996d1b041h,0f63309050358cfe3h,09d9f4b95ba10189eh,0132794b170b11522h,0ec53ac78da31b6f4h
 dq 0ef8f54d80a01b70dh,0b42888aec4dea77ah,0503a80d8962cd85bh,022f5df3599ff7480h,0f4297385d25749ceh,01ba61c2030326d42h,0838cbd046858bfech,09296e6c6556f3c90h
 dq 0859a162ad69759d1h,06fe66414eb168e00h,0357099feb65a2f55h,0bd1703e265a7b703h,0ebb2e2393810b41dh,00c8b80cf22c2ade5h,0e47eb24c74d87607h,0c1db1c475cd37e61h
 dq 0b14125b180bbe3bah,0d92fc7ca2a87eb46h,0f431a5a9034454e7h,0abd09c61567dbac3h,0c49fcd1eb157b15fh,0904aceac758d956eh,0bf40d7f35da8949bh,07671cb4067f1aa9fh
 dq 0161320ea9e189c27h,0b6452a4e38295e4dh,0c56aa6d60fe7eadah,0e5dbf1988ccc9ed8h,057a044a47c701428h,0f82deb9795b0b4b5h,0c23a7a3c81ef8cach,09e077522cd612614h
 dq 0016b376252905df8h,0cfd984fce80b255fh,0cb0487b2ce06e44bh,0a7dac3e2932aa3f3h,00ab06cc64de7f6d8h,03de14755b5831c5eh,057a2615f1c5cf422h,02ff8269561279d08h
 dq 0712e88510d6e062fh,00038d9165f4a2271h,09b999cfc7907aa9eh,08b2efb629eddf85bh,0fcc4067f102eaedeh,02e3b1fc3c189ba3bh,0f5fca2b40fd91b5ah,03cb075becade3ac8h
 dq 0e07f4cb4d8120125h,052ea67ebed38b068h,05d72ca709413d9b8h,05855080e5e3f4d6ah,0f6245cc5c5ea4b03h,08f049da40c1c547ah,04f59ccaed7713bf9h,0c1e67c49a9692651h
 dq 05cb8dd649fbc83b8h,0d92058839c26ff64h,03cbeeeacab2e147ah,05da2ce868f5e10d4h,0896a86b1c7adb009h,022e5b5fcecd0fb02h,01d56e779b5833380h,01ce026775a3aa6a4h
 dq 09f6131ab64fcf44fh,0326f7865af076fe1h,04930906b579a8e42h,0141907f673c88ec2h,06c0000001e17df0ah,046d30cf801b18ca2h,04385edd0066a4fbfh,0847683629b6bb6dch
 dq 0ac5289d000d02d63h,06406185ec52347b7h,0d0f4b64a58d52b20h,03a16f8df3df68128h,04754415e6ad3eecfh,0a4a6eef4e5b25b1dh,0345d0a180262f7c1h,074fe6d97a8804794h
 dq 0c8611d29c5e8b750h,09b48f8ff6e52e98dh,02701fa6791e3da25h,0b622f13a0b74668ah,04313d978d76cc720h,0e692f773d17e5c80h,0ad08716fc8c73291h,0a617182ecc4865a5h
 dq 0a918e631f5255943h,08c265ce8916b51bfh,09a5ba56a81ad139bh,0a6a4c388cf0ddaddh,0358e011aeea6a917h,03409c4e302d54d59h,068be13a2b738e7c4h,064faedbbefce8409h
 dq 0bcaae0e28f5a6f20h,0ff54884d5369afafh,070539b8523808719h,0c73e6406e43e4225h,0341444c1dc1bda93h,06c688fb50a0dae43h,0c5a98377c0978a2dh,07f7eb94795a4c321h
 dq 0ef2c83445b7cb2c5h,0bbbde9790bcea096h,021b5762e0cc27e0fh,0249f993195c0ac64h,0eb4ee48ecdbc8ac3h,0c847146a8a7e60bah,0b3e1e8a1aeede3ebh,0447f01aa29b61128h
 dq 0de4246c5884503d1h,038ee22fd5efe8a37h,09b0a4d8421c0ba5bh,050d5048cec5ae200h,0a363e888169b5a66h,01761f17b4c5a0065h,03978e495cfe91ef7h,024b592c90c41ea77h
 dq 04e2bb02dcee9fb9bh,005eeb8c6ca34da82h,0db3abe2c14c291d9h,0ce730904ddab1844h,0ec38262a49be31beh,07874bfc1a5b439deh,09c1cb5b2f9d9fe28h,0029a73667ec506a3h
 dq 044b149e9f291960fh,0f49f51266fc8d8f5h,0e73f31b37e4d4196h,0f2d95aff323b58d4h,09678e1568c903c68h,02d817dbd1e132c3ah,0f7716161a2b6ee17h,035baad0cd1e8e050h
 dq 07ac45f345463a050h,0ec09f35b1eafd9eeh,060e6a7dffb99fdeeh,08f70b51cefad55f1h,02c264d2699e6ecb8h,04e9ed6aa4d4a1609h,0aab4751fb09fe6d5h,01effbcea8f9378b5h
 dq 0530ee606ee8e196eh,03f3ac17b178287b3h,0997ecf86ff75ec09h,074ed02945ce6c4ddh,053f9b7b803138fc8h,0193a4c161e795252h,04d59c4f372868f65h,0af6542451f6e3fdeh
 dq 03372bbca96e8f08ch,07f882fcd8bc7c1e3h,0ccf2ee2ae129fa95h,093f651274fa7d7b8h,019a93e1056e01a9fh,025ed5457b21acfa1h,05b56a1b2b21665a1h,0772be62adf583ca9h
 dq 06a3beccfa979f20dh,01e39a4f2cfb1284bh,00f7929f0c910c742h,066821092217ddbbdh,0bfb5993cf63ab853h,0f7454d122dc0d0fbh,0af9ce82ce5639c0dh,03ee223e7751c6f0ah
 dq 06365ff5e1a385e89h,01dd107f39f4b83edh,0adfb13fd0a328e94h,06f97fce4cd7d0e7ch,03e52fa85619e574dh,0a4fd640317ad18b8h,0967b3f705a47ab77h,0216667d490cf2511h
 dq 04ab82e27b233b6cfh,040e7d38eb4495854h,0920997e4b56cdd3dh,01f16ef8ddcf22d94h,0ec270a6b7762efb4h,0d85d761fbe3b2f03h,0a590568c70de1851h,014428ead72c38742h
 dq 0384c11a8f2d45475h,0a4c9232d36160988h,07474c5a180c5c6f0h,017d0897f47b7d566h,01f94099a97ce2575h,0e9ae6955059f8799h,06cbf8eed20912ab2h,01c18278bf6048e46h
 dq 0bf3dc6ebb95ce38ah,07e8abcfbc36e44b5h,04725a9ab6e22b9b7h,03db54b121b08b3cdh,0a754888b4d8d5066h,02f934560411707f4h,0f165a84d175cbf92h,02425d2d8564543d8h
 dq 0c2130b0052f1c7d9h,0411444f6148dc166h,0bf08aed14d31ae18h,02f6f5f89a7ab748ch,09951483523515a97h,0b2aeea7f8a2b0d56h,07c52945ad5534a36h,0a85df95629e19a9ah
 dq 0cfb2aab5406ef5cah,0be8c737acf61b38fh,009dfd8d9d06684d3h,0121ee9b4454fcfeeh,081f5f59ee0b4992ah,0b9694dfb5bb9814bh,0b367891beaf99e04h,010bb62db37c79c9fh
 dq 0bf6f86ede690c992h,0b597b128fa988a0ch,0579c287fa10e075bh,0706f4ba497cb5901h,09f1b9c49ee6fde76h,03c293532edd5936ch,0668db0ae6ffb5dfbh,0373b1f45a758146bh
 dq 023cf138dcd63681bh,0096ce92710893986h,005e8cdb9c6fd2a33h,0cfddbac810c7fae2h,039072c2ba6b02902h,047cf2ccd3ceac6e6h,09013347a47fb192ch,08e656731d10fef98h
 dq 0105d6146ef22acf4h,0354fd5797d8ee3aeh,0a23856256403fed3h,0c10e5f5b32da6282h,0b5ddf2a106bd96c5h,047bed59a84d91153h,01202a76ca5f3d882h,0bf1eec8f91f61c79h
 dq 0fb4c5790f76a2c16h,0511f75df5ceb0719h,00a2d6f8f80e5017bh,0c4a86da96e322774h,0ff1fe7489527e661h,037f262a2fc5e9befh,0e29de05a17341e8ah,05cab9a7ab4f785dah
 dq 00acb5047e4cfcbfbh,029f817e6c3cbfcb8h,0106387cde4f62166h,0811fc92219e9f355h,0fb282ec713ca4aa6h,000395ace4d8904d4h,0f96b061ae198640ah,0a2d763287b7479c0h
 dq 085e10dd8d0f46a01h,0ee0c01afbd5e3e78h,0e90226e2721d8f41h,02b5b3afab8a4aa09h,092309fd7c05157b8h,0a327c924816e7470h,0e8adfa10ab77fec7h,046a1c97056579940h
 dq 0066ef8dfacabc858h,0ff28bdae367ca47ch,0d8198c8e368c8543h,024303856cf153ea1h,0606bc5a1c09904a8h,000ed5634d67db8e5h,006e9291920fe19f6h,049b62dd98e45fa13h
 dq 0de1696edc39624beh,0cc6a88cc3974a5d6h,02e550afbc167a6b4h,06191606c84a36f18h,0a7183114350629fah,0b340b1db33632f68h,0f6d213e1fa27f68ch,0c0acc01c974db5deh
 dq 0406f83497d9aad7fh,0f15ac1720aa075b1h,0d1f5c90ed3705106h,04b330a6a64eeb22dh,08a3f04a368bb7147h,06a4983a36edb91e6h,0a7937f5f360cc068h,04e462ab5abe007b9h
 dq 0858869db7496a797h,0ca0897dd1a1e961ah,06a47b41f719b8aa6h,0afdf1f2f1910398ch,0219a4cdc218edc71h,01ee79fa9db8a0ad3h,01a258e37e1a678d7h,0f3df45959089a387h
 dq 073f8c1c856ccd53ch,0dc43f81cb7463309h,00630b1d46d1eff90h,09d2038f526cd0a6ch,0a3b0fc36b7b2b839h,01f752beb9133d1e8h,0786e2f87be388c56h,0026e3fdef6326f88h
 dq 03c5157c8ae72fe65h,0ecafa949cb65cf43h,09b923d1dac2c8ddah,0228ca2e5bb1c968ch,01912cb6399cbba9dh,057d6d33ae9f97a91h,0642a21c0f495d3e7h,0a144441d1caa0d8ch
 dq 03b02d64cd76bb172h,0915c7b0e56dc667bh,0274ed5900c1295e1h,026cb7f99be35c495h,05d860ad57fbadf5eh,0db43310fbeecf4edh,061842c519f73e0e2h,01ca0ac939588efc3h
 dq 04b1b21d6d42f01f0h,08ca933c3c8162f0eh,0faa60343b2036d70h,049b08579d324db3ch,01204f3b523580db9h,0f62295958a96e8a0h,0c7a5add4e54a5acah,0a0ba4497f610aa15h
 dq 0422abbfc7e77468eh,0aebe358d87b9094ch,071fbd9c4531daa1fh,040a08c05bcdf8543h,00fd5e9fb13807ac1h,0559c276fd52719e3h,0d945e7a34766a7deh,03350623d5ebf43d7h
 dq 0de32d9d2196c59deh,05bcee7ed5966e5e4h,05e063ae6ea8cb6e3h,0651d582269f43e81h,0da53471d45065e63h,00cf5f732723e5d39h,0a4bcb61101e44198h,0eddd9bdf70388369h
 dq 0379a20b48394baceh,0d0a807b0afca2a0eh,023aea80bad32d913h,0c604448a7ab3c192h,01aaf87b4dba55952h,0c31fe49307a4ecdbh,0f463a451ccea8132h,0b0b49ffc6c50babah
 dq 0632506e2d98069a6h,02d1c5b2726431146h,0bd72c1cf7e2c45e4h,00797492dcb592772h,0661ef27c48404701h,0a2b28caada5b1816h,0cad15c650d817dafh,09cd21f7e272c7f07h
 dq 0d933def0b11861e1h,051f6d76e3c12fca4h,0fa0f4e0e5ef726d4h,0b89aa8bf6f4bccd6h,00224a6616f91d990h,04aaf0dd1dd6c3604h,035beb8c007a3c1dah,0dec9b36b5014c37ah
 dq 098c30c94b68abf77h,0af5118009b467d60h,0ee4385a60116f947h,01d88fa2b77fdc317h,0e831f046266a2fdch,038a6cbffeb38a049h,0d3fb697dc4ea77bch,047bb0ee4cd8c6672h
 dq 008fd88d94981d5fbh,0b2ecd0bbeb45d4eeh,04fc2f2b54bcfd619h,05eed58f5f2a3c740h,0e1152721c0ea8770h,07aadff055d297172h,0d1e9676f26fb358dh,003ff7103254d1e7fh
 dq 02d4b5a89da2668fah,01361fe74c85a0eb0h,0debce5fa8aa94b30h,00f0fef76358a05cch,03787f34b0ab7e5dah,0d8d4050c191a1d6eh,0e29578ac00087178h,0bd8886642c059a1ah
 dq 04ad5473fdd08c268h,069dbeaae405d810ah,0fee708c29a34d173h,001b2f9fa75c0dfbfh,06f928592adc3b95dh,0f36ce4b7f08a00fbh,00cc72bf7ece1cd6ah,0c4e7092abb68d548h
 dq 080d58173b06b4408h,06b925c30052aeea9h,01a47652527245958h,0c2c1eddb5bb1e1b0h,0bbbae668aaf6ed8bh,085f7d605014ead0bh,0169a03785a3c9fe8h,09f255410deaf96d8h
 dq 000ca980e965418a4h,0882f45cca47c0000h,0ae06719a9c8644d4h,08ecae1c246588f15h,0a5e69fd22fc8f069h,00251909624aee213h,095ad330cd2414020h,048f84e3805919035h
 dq 0404f523bbfa968deh,096e3dd6ba421bd40h,052cb503dfe9466a7h,09a7a03336437ca58h,0c43be1af3eed6603h,08cc90d1a2f75e1e2h,00c4c3bdd21620494h,01449f3b6db5b9627h
 dq 04c6b54159419b350h,025b3d3217c95a35ah,0b1cbf59c17249ba5h,03504128ad9afe439h,026e097376e7bba29h,096d14a0f359f5e79h,03988d069589ff9c4h,0c8000cacdd2142c3h
 dq 0ea73a9024f31fbach,0c166833d1b620c6ch,0cf42aca2312e5f37h,0be75847e2e3ae9c5h,0f6477eae4efa8959h,00ea2a6cef799c773h,0846313ccb2853b78h,0d25256c58f17acc2h
 dq 041992f57e867f447h,0a6b28de755931416h,06027148c736e23e1h,090c5e162129817d3h,01fa61614b2276eadh,06a3ad2458a1b5b22h,0cdd3cabcc7154665h,00b18f0ac673f4033h
 dq 0451f086966c17fa7h,08952e5c07d9e75f3h,05f5bdf577203dcf8h,0f8dba3580c7eb5dch,0df9bbe0c8e13f116h,063fa330390da32b3h,08b03df1b1829aca4h,078241e6094f5d950h
 dq 04a7aee7dfbc4d9eah,055888e4fe96980d8h,08ad017ac49f1a657h,07db58aba84be058ch,0c4be09038eb8885eh,0caa15ed2d9e07241h,00231e95497d653cdh,0be19d1bbbc3670bch
 dq 062e6455647e6194bh,0d3d64b7e93fef067h,06780d68bda75a6deh,03a6a557727959679h,013eed49d987d540ch,0a481e7fce0c219f4h,05805666b22505745h,046173c2462612aabh
 dq 09bb605cb01c76256h,0a282760229d6a675h,02a5b0d9a343a031fh,057094f1eb33811d1h,0f721268e466adf9eh,0a3f2fe1c7c2a2d83h,0fa86708436b455cfh,0c32100878d3447f6h
 dq 05a2fdd2e97edbb99h,09bb2df36bcc65ce6h,0761dd660b0585526h,0074f660450ec11dbh,0c2581be0dcf0a7a1h,003cd744a8a692f28h,07f497d207c494b6ah,0355db6617ad416eah
 dq 06b37686a840cf6e9h,0568633ecceca410eh,0fbaf4304e4f1cacch,098d48613a4b78d71h,01c73d9fd30863b6fh,01d1552fb3151a930h,0e9428471f9f2690ch,07ffc51cc53e9bd60h
 dq 03d6672c207f210dch,064c741a07fe2df89h,0a69f5528ec406ff3h,0f5169b5a17ee8aa4h,02de300c8be453917h,0e477b01483f18b9ch,0d060d5bea5a8feffh,0460b94af7abdb8fdh
 dq 01f04da68f68e9c6bh,0f2c9a064e60b794ch,06eae35981e6cabe4h,06cad19426909488bh,07f2f42bcf779440fh,0b20d7f022c3540e0h,001fb8b34563777b5h,0dd4fa849f1cced66h
 dq 0c56d42d7e6e31a96h,08c59236743d5f493h,0b2539a6cbad4ba0ah,0f4fc05191e909798h,0a311d2c37786177bh,0c36be44c1c4f2a01h,0c3a07aaf580b22bbh,0aa9f8e88dc2f7f46h
 dq 04086881ed219d048h,00518a48864f7fd87h,0cde36e45daa56a5ah,07ebf6fe30600b352h,00f5f61636bf8327dh,06a28ceb60174ff8ah,02f5f29467a6fb22ch,03a636bf8f6d16e0ah
 dq 08a94e5dfb19d0c19h,0ff599364d88b05c3h,049ac4eb633ff7800h,0869bf35127c827a5h,094b4b5a1fae03232h,064ed342e17562e56h,00e2468b2fdacb3bbh,0359409f47be04aafh
 dq 05359ed1a597a36bfh,06f46310a543f4878h,07c40c876877cdb70h,0a49f46d813d6dd22h,096c61f340de52e74h,0b137997afb96defbh,083ff374500fec954h,0937c783608b521e0h
 dq 02a896d21869925a6h,0e2a68c25b7ee1010h,0be9921cbe7b5f160h,066e9784d8b6ca92dh,0d2cf283c85495fc1h,008fbffb3255b1c95h,01c8fd5d88f25759bh,02091d2ce6c9f8489h
 dq 08dd16d18df82cb15h,0cbd79cc825c468b7h,03101e21db842094eh,04d1cd3132f7f34fdh,0c1cce73cfb405e82h,067341f5bbbe0b670h,000cb468f69a84a0ch,04fc79ecd4727b948h
 dq 07e4380c0c180a190h,06d29630aa099cfa5h,02ab30cdce6aabf87h,04b461a7e6d758dfbh,070b9549c497b7084h,09d2786619d6c439eh,06162991afc97613bh,0613920e3e7b94e73h
 dq 05a3bdde159b4298fh,0a6dca514d942a52eh,07bd05d04364e8e89h,0c34a68a1f039f815h,0583c7aa60c5d2056h,08ac194e594108ac9h,00013f50d6b28940ch,0889be781a751579eh
 dq 010179c5d559ba409h,0d3ea37782fa12bc6h,0398f1e66bbba89f6h,0a25a044628096833h,0dd381feeecb859f0h,0d1332b7088a30da0h,0c3e0e1f495e7fccfh,08ee0a536d7432c2ah
 dq 07e1b30ef2d41cbf3h,0a1a585064ff069c5h,09090c319fc575823h,0b2d9111ae4d114bah,070ca6c31d134d930h,0fb7e60590b3b1ddfh,0434ddabd4edc20f8h,0d0fa1b7885ff6e78h
 dq 039eb31cbecbea2e2h,0b58e65b6fd96a8f1h,0cbeda8e42bfb5abah,03459e7d672096e40h,0503c82528e5564efh,064380171fbf8d115h,07d9a3020f890a1a3h,05f4573ca22ebdbeah
 dq 0e87422b4a76cbffah,0ece0ce8a68a63611h,043ba03b749abc63ah,02419ba38ac111302h,067a82938264d994ch,0357bc9f64e837c8ch,020153969cdcd141eh,0b61701228ab05f93h
 dq 08d73b2d7a18732c9h,0a997ee5909d5df0bh,0ffe8469be4e1267dh,032c51a6750ea813dh,0589ebff911c3e2ddh,025fac5646fea58d7h,0970e6c15712d80c2h,02ab151a0c05856f0h
 dq 08a90c2b7dbae78c3h,0fa5b337f320f3694h,08ed7109eefead1c2h,016708705e2c037d9h,0e852cc3675f8e920h,0afa43dc29f295a1dh,0ac462e640868808fh,0c561757efd9088f7h
 dq 0ddb1ebb010fb51d0h,079af6e05e49d46b7h,0820d59335c3fe486h,0ea35a2f094fcaaf6h,069988058d7514d33h,0fcc966e3e20d78c3h,0413ae090c8be8ec1h,05b49e0758a56821eh
 dq 015fa8389361a4afah,09faa085b9f5e2727h,0c83714f3be19d3d1h,0fdb53798634ec8dfh,0fb2b0854510fc5cah,0c062981df3095279h,06c38fdbd9759afe2h,0b5f45e048422bf8eh
 dq 0b4a40062f93935ech,0c9c4e5bbc210b82ah,03d4bbb2e76664a50h,01e6272a126a049a7h,0a36002a6c96f366dh,0170a1e03711ce44eh,069980c6c125f1f0dh,02803700ad233aaa2h
 dq 0b46e768083251eb8h,03373fd84b22dba26h,08355d1150451155fh,0f058993940fe60c4h,0f95bab07e10ad8b4h,0c0721acd8a62e964h,09c65df7399675fc5h,0bb767b484563b0e8h
 dq 05da296840617374ch,0f173f69bef26ad96h,0f9fefad9a3bcd135h,0dc4689fbd41a82abh,0d5d1ee37dd322c89h,0231bc1a0f026dfbeh,062d9c1e2994c6bbdh,0801e8604618fdb7ah
 dq 0149f2528c9c7b24bh,066bcf5d61d51ea8bh,0562c19a154f6c3fah,032cd4fb837d3ece4h,04aee8a703fbe7ae4h,0ab00a81905557b3dh,045d219cfad95b67dh,02f3039aa34230c32h
 dq 093a255f37e073ee3h,0a513dcb121afa26eh,036fe7a8e29da6b54h,07ac86ef7f393f322h,0460c558368e38710h,09e15ffc77c0716c9h,0cd9734fc02a8b0f3h,0b2c6b4c25dc63952h
 dq 008e370c4384bcae6h,0dc402b967d2611d4h,007d77398db80f1bah,08bbb568192db6d86h,00641d6c3d190f432h,092a9f2898f88f26fh,0896e3ddddd747473h,04aa9a5e872b563fch
 dq 02a0a3605c97a54e2h,0a9e1709b6fc7891ch,066c8a765bd9ea234h,0c8e16db52f8e89cbh,0c0c49ddc95b3127eh,0864e6612d81066f0h,0ae6af7cff1542d91h,0dc537eb6fc4b7e09h
 dq 014efd67cd2fa96c6h,0339c9fa8a4603194h,091b39d3c99b25e98h,029dd56b084793f09h,0c73f71250f48f15dh,05140113f5e5d2e4ch,0a2597aec39238a3eh,0891ed6c2d372d7b2h
 dq 04e45de6f078b4f23h,018007a5b64a4c9e0h,0855c2d835c3b7f91h,0b3c95ee132ac9495h,0e34ec47857da7831h,0a0b795b1b24e5429h,0285a75aabdbcc740h,0b20bedf89806139dh
 dq 04314b9e9ed0b28cbh,0e33c24d4fa1c6433h,037e2fe4856fa931ch,078afc54c49a44b93h,04c9c81c1ab7fac23h,099ea6f6d2d9e07f6h,061fb362571143ef3h,04e48c9b6f779a9f8h
 dq 085201d70798cdad4h,00100a7beb120449ah,0260e351ccc1ffb9ah,0d4e0ff0cb1e25580h,0905cf8a89f29bfc6h,0c23487d06a59c66ah,0154e0ff878c7b853h,0ffcbc9720ac2aab3h
 dq 03646269e5a813cdah,04a38f745eb809416h,0d7527b6e4bb89a0fh,011e3f949e6b15728h,054c85e59b0cd27f7h,010cc3e354a53fc1fh,0011694f5fa33162dh,0ea2961f04a7ed653h
 dq 0cc6314023fe184d8h,0d27a09835b2ddcb2h,090128cc24f7e3cfch,0e46b69e9e1863856h,08030a91000000067h,08fc1b5cf79105ceah,05013c7034a8b7637h,0b85dfb67710e447eh
 dq 0e5625eca5da07a72h,06702ee8a553d8883h,0c33b0d4537ed5048h,0c812fefbe274e7fah,0c258e87da76d97e7h,0b70397ae3087bb7ch,0ca645b682d867a39h,09da2a6ca2868c017h
 dq 056178841e4eccff1h,0522c7a8425a35f14h,0bda6c44b54ab34b2h,06fc014f8ee3e70e3h,0f2215cc1b626ee86h,052bd47613c28e778h,08942bd3ba46d14a4h,03c212579c01597dfh
 dq 0fba8104d6df5a7dfh,05c58f07467050adch,08c37fad4a94b3007h,01e6dd3626cb0a223h,01395dce0f595f74fh,038c94b0fafe493d1h,0e243b5c64e2b1200h,0b042e243f079e01ah
 dq 0d1385972f48b2f10h,09f4561bb7bf6f9ebh,0b1a6eb2194db5a04h,0b7a54e707cc59589h,0d9ed1bf929d9245fh,05c26d759d38da9c1h,01552dcccbe0bc829h,04eff4b4f331f1190h
 dq 03139b1bba749d6e0h,05b019f1713b7436dh,030e1aa0d078dcd52h,04e33942480d85b98h,07db80c46ef001256h,057bd875e5939f1d6h,0775d6dbd9b47c37bh,0419f26ce8a8a8499h
 dq 06af72c0d585f9f40h,0adb90580c6da572dh,0d039b52b020bf06fh,0d2d0128f801a2210h,040d618712749845ch,0f692d5da3316997ch,05c987677a8147919h,0a8d4f43bf6719f27h
 dq 078ebeac2695a0fd7h,005b27e0e96b33e89h,081f3f8ec2cfd827bh,04527b1b9ebfc2859h,05720c6a29c9c6c24h,09f9ea9c091280161h,088eaeeb39d9dc765h,02cfb72c44ed81a43h
 dq 070fc9220e8403549h,02bf0129d714bd57ah,0ddd7b26f73805ab0h,0d85f637d4a940e9ah,06997bca43b663a12h,0d5b430e0a8e8c257h,0be5d3a3c5800db8fh,03585d5af5a05119ah
 dq 03733ea7e1e5c6348h,04792f28f754844c8h,0ef9a18a15af7fffah,09e566ad563f8302ah,05e5e0fc13c3b7791h,0eb36aab024b766e5h,09125d3213bac94f5h,0da8d3e429cdcd65fh
 dq 0aaaa4904b25bceceh,074114ea89777bb0eh,0d9d8fb7fb592b79bh,0352b13d273cc1860h,0172702af5eb688ech,08b8e12b88cdd1fa7h,0df65bb45c93af269h,009e6a0ddd7dbe404h
 dq 07b36b4ac48791bc3h,048b718ebc889bd87h,09728f1eb03d6b62eh,0a5be2a4f8d70fc46h,0bc01ba8b818dad02h,03e2726a2432dc445h,0b590f65c9cece68ah,0528d7cce5e101267h
 dq 01ec725abd7620750h,06e079cc8c41be47dh,00f5ffb7b8538848dh,0bb52b33ab957a919h,0a7771df6426d2ec2h,0d030d57b19713d38h,0b48c693b2d69c80eh,0f2940522dbeb5600h
 dq 0436b43625fb91182h,04b27fb5540fcd111h,03f06fac658ea0e84h,07306f5db776c177fh,0e85d82fa00732997h,0be3f4cefbbf80537h,0574257f3601c2e80h,09001793ca7f1d9deh
 dq 0f3b172744863e19eh,058832e53fb266f97h,02aa397d187ab2efdh,085d3bbd1ea146373h,0bdaad04389f759a8h,0651a5716d2b3fc95h,06e39753bb7a29bd4h,0fbcee02bd65aaf57h
 dq 0053252bc57bc60b0h,09f6466bb666947b5h,0ec4f869d3315acech,00d46633dd80f4758h,03450dc6e66f808a0h,0e42229332345f934h,04a63dc444bdd9717h,0d845c180724722f0h
 dq 07e319d7952d4d69ch,0792d024fe2058821h,09c2618910ab6c36fh,08cad762e82349b81h,01dac2d09152e72e9h,08826704becd2d974h,0d651a90df04caf40h,08da34e846db4e76ch
 dq 024802600099dd218h,045d96637f6efd7c8h,08db191da50d9a953h,03f1e36da27058c10h,047a99b49b4824682h,0651576668ebc3f8ah,0c71829490d28688eh,0a84cd9a65ac4c4efh
 dq 0df0088dfb6f5d637h,0c9cb8ca725b83e83h,0700870261bf42108h,0f8cfc14d9ac6ac2ch,04f09bc83003498bdh,0a38e48abdfa9204ah,02fe4933ce0121edbh,0f2a5c9e96d7efac9h
 dq 0d31fab00c47288dfh,09d073b29a7dfdef2h,0adc8a05c86244403h,009dcfae6fb7b7c8dh,0452986db8bc94d1ah,0ccb9e8a57d745a8fh,0fd8ef7992e822e08h,0bbba2342f20ae230h
 dq 0e281f302329f6b35h,06002f21ab165e65bh,0d29bef1a3b799277h,0b1af2ced03eadd28h,0a3a9ba2229b95d84h,055868cd11b003f91h,070e778c1b5513ad7h,080c27082cf403afbh
 dq 0138c1f56011ca8cbh,018f5b519434f492ch,05846a4eeea6dce84h,0b2f03496e3db99e7h,0c719ce69e2f830d5h,00805b878d0620e86h,093aab587d881d5e9h,0e87ebaf52e506608h
 dq 007cd877b91a3c3d6h,024ced4c96e75360ch,0d90425209206e139h,01792937b84688435h,03356f3158012b48dh,06bc3c3bea029bb42h,0c6440be2207f44f2h,0a20e2e0d736712d0h
 dq 0d68ff1018c6c90a1h,068b4188d3c38cdadh,0a0f3785adca7c89bh,0d3cb3bd9fafa08bch,0a30a77fe6aadbf6ah,0c3898273b44ee589h,0053dc74bb415a683h,0ea6b0f6aaa649f44h
 dq 0359ae7757fdfb6ceh,06749f8f71dd709bfh,00b6887c2fba371dah,00fede78deab40b35h,0c5937f73d7bfae9fh,0b705a82b3ed90669h,011a360bc509a84d1h,06d6b80de9d49115dh
 dq 0947d5ce3a4d356a3h,01510c60459996bfch,093311ce29e8dd8f8h,03c49ce0b77116dbfh,077c3b05d0dfc9e77h,02844cea945475b48h,03622bb3164719ecfh,0711a716f4c0ff323h
 dq 0e2cbdb0c70f7e73ch,07c95414eaa3f81f5h,0a481907b5bc59242h,03b3d7ae56b51be17h,0a3bc4de444aff5efh,0b755ad027d4e45cdh,0e26e9123a9eef3ebh,0bab143cc7b88f685h
 dq 04478fbff524c329dh,0452bb92b43a46e58h,03b036ed072a344c8h,028ca8c60505af087h,0744831d6194ca874h,0b8a61e53f3e5e550h,07576c21aed3e8ae5h,0f9ded4d15dd184d2h
 dq 04c9fe623a398ff27h,023518b3bee3ff67ah,0a7dc513c762b5309h,02c78829ef8053c13h,03040eed71831c41fh,0b03085c7876171f7h,02057e64e50d80b2ch,00d4ff27217456389h
 dq 01a055b55033c1a0bh,012c3afbdfe70b797h,0373f92fb5224e840h,0b265393ddacaad74h,08d47783b925f9f9ah,03e9d9dceb718899bh,0b802951ca59c79edh,0fab568fdc057926ch
 dq 0ebef69d3cb8201dch,01616c2fdced62a45h,0950a89ce73ab3eech,0ed2aa03cd70eb7a8h,00c354f08e91c1ae4h,02b585d687e3f354bh,0483d45c515cdfa47h,0fe354f8a8bdb1399h
 dq 0e206a25133a85e57h,074273e4939653527h,0647218a6093b45c5h,05133b27977002dbah,0f871c61d4293e973h,043598b3c3f4d28b3h,017c0f1703dbc30bah,088fc0ae796478ab0h
 dq 0a2b69394627609cah,017df50809bfc49f6h,06567f0a78acaf9ddh,057e07616408d9abfh,011f3538afbf58824h,06c936cc9e27f3e60h,0e6b7cf1db8e0d0bah,0f59b2e9b8a152758h
 dq 084d402f207b8d682h,09e80611fbeeafc04h,07cab509d48b45f96h,0f8a31420b800c968h,04497908412058edbh,02bbe0199d491a269h,0c4eb40e788ae4e50h,059187ebab67d7ea8h
 dq 0c91ae1b5e105c05ch,0ba5dee7aade11df6h,07f16095eac6b9b66h,032b430d79c338d1dh,0cd343f683be11b49h,031f7df351a14e084h,07470a9436e9f36e2h,0ddedd1df9b4bcc59h
 dq 0e162f4c84e047cb8h,0f21a319bd39a7d00h,03cffdd17c485ca16h,025453b44a9e289a3h,06f8a9e83360496b4h,08468267ef6e35e41h,07e6e652cc3a2d132h,0c4b71142888e4379h
 dq 04da996b435181aa9h,0e0798e4b2def909ch,0beda84ecccf1acd1h,0a4dca1ce84b05755h,0c9c5111382136460h,0559a2d5f1c53cd9fh,08151fca0d8e6585fh,0df8d9db475de5412h
 dq 06005ee07d191ff4dh,02a19671e6e2e0685h,099ab483de238b4a6h,0059ae8cdc0dfbc49h,021fc72a51930565bh,0faae3037fe793c06h,0a09f7f1e021e5807h,09de00d8f8b622d6dh
 dq 02f9753ff0eb3b724h,091959f279e33a022h,09d6d680a4991407bh,08255d23d3b11141fh,0bf9a473900ac1411h,0a8227281b87ad054h,0807531e521d5779fh,072130d1a28c6c6dfh
 dq 083635127b5706da8h,09a6eda21467db4f0h,070710804ea126792h,03b8758d303f35115h,02cd03abded2ef8c3h,0434e737e52b0ccdah,015260275f9778939h,08ee43ea944800428h
 dq 00741c3c15e603a8ch,08a0115be198015f2h,050bd435c128e219bh,0d38467a2705ac1aah,074fc46459d657e3dh,02351e8b0a1cfb55dh,009c30dae63b13cc7h,0cc000000009f8922h
 dq 01e45f732786cbe19h,00bfc8705597dead5h,086883176a8ebbffdh,0a80e315f1ccba4afh,08cf8e67d249860e5h,003f0488d0ff7c491h,0f055b2d2c75ed20ah,08541a5d31c618518h
 dq 0803db66a86a2ad40h,0974376f6eb84492dh,0155fb3bc3d3a518eh,04372070b44cc5270h,08caec8bfdb48f8aeh,0b769bb8762e89b7eh,05443b18fefe4f1dbh,0db456bea308154ffh
 dq 0981aebf89073bd64h,03eacdaf0f5d6c80ah,05a2f879509e4c50dh,0cba39ae903a548e5h,0d045e1b0af1791c8h,0b3e9659d80538c36h,09fd9e862d250e366h,0d788e8fc8bcba2edh
 dq 01489c2089719ece5h,04e22678dcb5e0b86h,06d78b63bab7bcca5h,092723b6f30abaaf5h,0e199ca88f0b836f9h,0e1a12c25ee6d30d4h,075e04b101b3591beh,04a99ca9c027525f8h
 dq 0b2dedcf4c89a5d11h,06963640fe56d483dh,0fdd92d369294e858h,00a139432ebf17e74h,0ca4d70b5d09c4ba8h,00ea18ece73e77c6dh,072c5c9a529786c19h,02145b3e9814cc824h
 dq 022cde4a03570ba81h,0cbf8f06582090cb8h,03f215dc438dd9d88h,0d6547183f4c5d316h,0832b678ddab91fbah,0afc59bd12b6d2a78h,0a766c99b689f2c72h,0350401077515c143h
 dq 0b4565b62a829907eh,0403fadc67cd07e00h,05bbcdc13024eb243h,058dcc90d9e5dfe80h,067b7d23e3c2a1961h,044c1b43de8b3230bh,0f34f91fdd1999af5h,0c5d6e3f0675bb9ach
 dq 0d31483514d692dd8h,0d47e13869551c9aeh,092cf4fa8ee9f5e39h,0d26d3e4e4abed451h,0345136ba29f479c6h,0df684e0f07f747f7h,0aabed0aa8da62c19h,040e931c3bf60d412h
 dq 0bc4b82a34e7f46bch,04b8a854f402a1838h,0d8b02bafc785f28fh,0da976ccba6b1a3c6h,0cf5411f514fff7c7h,02d2308793418cfe0h,0a2ba2e3d86e81c39h,08a401849170d2247h
 dq 0e1ce7df52165fd8dh,011d3189028363b6bh,07106cf80d52e906bh,08ed108ce59ae8b22h,03987de7994761a98h,0a9edc84ff1d1a3f8h,08b7fe6e2b88292cbh,0b6c7c2522b7d6d42h
 dq 052f0d84ff8dd27c9h,0a8f9e0daba1672e2h,02375e69e12620786h,0ac0b1e690ed6082ah,0667da8d14d2339a5h,05ad5d96a183c30cfh,07d6c3960b72f52fbh,059a6261d1ac0d802h
 dq 0b4ce1e3cfa7f94adh,0cea7faa403ec20f2h,07dd42d18c423d38ah,01ba6de053d6bd12fh,04932245544f3bf2ah,0a63c788c899505f1h,0197e6df62fee37deh,0b944f319c85d83c7h
 dq 03e5673ac12a32195h,02e00d79fb0bc8642h,0c9755a42084f7dbch,0ced90483a66c21cah,00bdf1af4e8ea4c44h,02024ba2ca574a45dh,02c99ea1cd76f8ba7h,013de3887114acb64h
 dq 0ac05b3ec6cc3e320h,076a7eb29caea0575h,024be7696c93980a6h,0a5712ee86af7dc68h,09ddcf9496738707fh,0c23f232147bf2419h,0e2ba23e2a6e6238ch,0a7293270aa907218h
 dq 09831f52908d647aah,018e611f5082f2da0h,0e78d2a59e590a906h,0b65689eeb82d5107h,08eff0d79647a07d3h,0ac26eb8ca258f3c4h,0b03f079beb350e07h,064115bf257053bbdh
 dq 06cbe79c70471506bh,0b99b77410037ecf5h,06f7fa3ba0b35d329h,09d3f66d0b4fd05b1h,033f30b8201233866h,0313cc6bc04b16c70h,06e22caf14af57006h,0df15f84e7c3dfe68h
 dq 035017021fde59c9bh,0ce8e0a516c5e5f64h,07ee19893d22e0d92h,0e9acfa305e6186e7h,08ec128c11fd36c79h,01744f6e43b693685h,02971e93fffbabe14h,05d0f4594026e4f2fh
 dq 0379b9081a2eb97afh,0f397dabfbe72d5b2h,0e01f330cffe27f64h,01a407952a040bb27h,0dbb38289e77bf222h,0a02616937ae6a57bh,04d37f8b190759802h,0697a58ea54a73889h
 dq 0483f767f72d106d3h,079ab3996ca88e9c2h,034d015b1c226fd12h,01341c12e118d8217h,018fbfecbab966b04h,0f004eac8268a01aah,05eefee4384affeb6h,09bec62afe12ee882h
 dq 024a9223798cb557fh,0f97286adf77294b7h,0e5fa05a426b69247h,0fd261ba123bc7cb2h,05ee7e158b769191dh,0c0b8850b0d11ae3ch,0ea6bd711b9ae27d6h,0cef89426daecd87ah
 dq 061458f7eff9d7a5dh,0e1bcd89beb4289e5h,00df8c8ac5ad95a6eh,06513f8daa293a87bh,0634aa63a573ff272h,0d85f005064c34724h,009fce85b1f0ec5c0h,0676f6258b0b7c9a6h
 dq 0b18fda7b546197f1h,023b29450034571e9h,06cb28dd6b5654b48h,09fc608383fcb1ec5h,055ba0cd3601bc6fah,0b6e64adb3de3cc13h,00f12dcd26346d425h,0bfcaa59a2b693eceh
 dq 09f338655e7797325h,0ac4f90bd7df6de7fh,007970b0c2aacb566h,0050c623be4a1473ah,051cec6ea1cdabc67h,091dacfab3e3da957h,087034b947cd3cee8h,0566cbb674e75946bh
 dq 0009f22d8349c21c4h,0271c201d2664eb48h,08f74b992419e67eah,0dc1e0cf7e2695686h,043b283ae3df1a5b6h,00cd777c38b2ff819h,0c97656a92cc49200h,055595c9accb3fc98h
 dq 0c248fdbb63f2fd18h,06c5e0615397b6385h,045da2e003b50fa01h,03b844b13000b84cah,010aa6f42993f0ceah,00c35ac96aa8a82d4h,083c9c65bc49409f2h,0e8acfbcb3367bc36h
 dq 05dd49a27084a7b8eh,0d47878c2dee0a217h,0642c899dfda43b50h,067878cfb1f1a7a22h,03a3dcdb11347ec37h,0bbb0c8e6ab1fbf2dh,02411fec490b07bfbh,0f6de53c0d6ea0ea2h
 dq 0320c6743acdb8c10h,0b541af65d4d932ach,0d388af975955c604h,08dc9e9635acff93bh,0a92fa914ce99328fh,0c8797d3d8e5e3c8dh,0133a184cb434af5ch,06a0bae4ae1db46b6h
 dq 08475a74e8b547833h,0eb331f7f4bc3782fh,07d0323cd6bd951d4h,046258df12ca2f16ch,0a7f7c198a22a4da8h,03d1c3015185d6f7eh,0a8155efec2916800h,0f0ed854b4453d5fdh
 dq 0f21dd554e36f969bh,02a35ddda0cfb51e6h,08e795ba332876d63h,04e6d5c2633aa1f5ah,02e46f6a63c3bcb06h,0426762e4b3c98eedh,06a54b9f6b4dd80fch,03755525596dc3855h
 dq 0aa9e4c2321b68d32h,0e39a2eb6638f6fech,0b9a779d8aa6ebbb3h,0eba394ccda6d8e87h,022201c53ca411723h,0409506b868f65010h,0876134d771991acbh,06e2413dd0bc1e405h
 dq 09ddc198b7187c483h,015fdbf16103b20aeh,0ff5d4979be9df8cfh,0dac06d0d1b34db4ch,0790152c90d7f9a7bh,046246c7f3d68817ch,017466c39c3e95c2ah,0804dbd686f81036ah
 dq 0a50d3e471eb5a0d0h,0d7529a0ddc2c8f61h,081f6cb1e2c314f56h,01bf5eb3fcebb6ef6h,0bbb14fbd15c68bbah,068ee5a860477aaabh,01eb3ebfe201d6574h,0d9e958e819379436h
 dq 0bec1a4accee49004h,0d81d83009417740dh,0afe4b7ad8ea8cde0h,0fe9cb8f5bd9e9771h,0049f5c3c26124f5bh,09a799bf894edc920h,079da47a66253abffh,07a1a398f28e2fbd0h
 dq 0de5e8a17511cef13h,0371ee8b6a3c50f59h,07ee8c80cbdfc1e9fh,0db8b3bd2de7c1cdbh,0fa5749f5de61cd34h,043d1303f02d933fah,052e85581c9c1d86eh,0746580b3107cddd5h
 dq 0d8edac6ea124bc90h,03db00919176d81cch,0269889055b9f9305h,009456095c720f31fh,0fb1a2fef0624904ah,076f7391bbdbf9c24h,05469edba28e48610h,01f5b169362f84093h
 dq 0ba10ee3776687bdbh,080d8469ecb8c5dabh,0ede5ab10a2447ed9h,020315cc2d8ae731bh,0a9df7f97d8e8270dh,0a39e73de555cc260h,050fead56ae6810b6h,0f8900593a64a799fh
 dq 0fcf48b8352863ac4h,08d6d35387a927f9dh,04847a6fdfc3d01efh,01b783bf4ddd7a41bh,0b9c8adeaab2bc807h,0bf3d45a30213f1bch,0a3bb797f859fa943h,0d158e02267d5b1f2h
 dq 085a06626fa7df46bh,00ce8c0627596c4e4h,04119477f5ff1cc5fh,0bee88a5076ca4e53h,07ef9f259def12813h,027c75a138be17c68h,074b39874e3d5365dh,01c1b1027597617feh
 dq 04d8199dda3996b62h,0169d8a310b3791bah,0c1cec77f8b5a99f0h,081325a6b7066a1ceh,0c599372ab4836364h,00f80358a4d3aba1bh,049235aa9c91ba509h,0000045cd196dfc9bh
 dq 00360f70793650500h,00ae523fbb51a4789h,0a1e5ba2b06536119h,0e60a58662bc788a3h,02fe421984eac6704h,01bf934e5e19c548dh,0efdeabf63f481e1eh,0bfe743b12c00ec13h
 dq 0dbfe6861789967d4h,01cbb91eba5f46547h,02490995a08320f76h,0a6326e9f828c609ah,09709aabed71890c3h,0a15d420f42cc93e9h,016e8df5ddc50f2e9h,0b22f7e1c458d1d84h
 dq 0101c8219da5c782eh,03c46f4c665ab0bb8h,09f819f3b4915569fh,0b71ef87f649d8051h,0675bce332514ca52h,0edac4ed02ad98615h,08ed78f5e1b28e7d0h,069ecf4137959efaeh
 dq 0e32b8a2762b1bedch,07df39665a6868b09h,04cf2dce61bbe354bh,0cd024c410c0110edh,05290d64ea7dba791h,0c4e9a0f95bd58619h,0e379b05d20aba223h,089273d6d239eae5bh
 dq 03fdd889a74f247bah,0e8704e4306771b5dh,09e12b12a272c03e9h,01f386fba624fb951h,00accbc7408bb0981h,05bcfc5d3ff36850bh,06bc5d283038e100fh,05276c6bd11649c07h
 dq 0329ca98a8b946e16h,0664617f87ee2a3bbh,07a6eaf12e84c648ch,0f4ca260fc5f872e6h,0063a5ab6d506bd98h,01f25e5cf21cf5454h,0706b8ba79c40d97eh,0d372c4b2634aae2fh
 dq 08c8a0d4ecbe70ae5h,068df698d4ce267fch,0283ecb8f40598358h,08df75606c6e0ca33h,00897faa4c40c11ffh,04ac7a4e67507886fh,040799bc1498fd722h,0eddb390fc99146b7h
 dq 04d90352a612b08e0h,0aef25b6419f8d97bh,0f3a016734f0ff778h,0f6fa0f5e05af74a3h,0e080945d0338cb32h,006b52304dcb61ea8h,03074d8a2ece42f84h,06134bb9afa7fe24ah
 dq 024b3eca22e651a0fh,0baabb42a21e13baeh,0acb4fb073cc893c2h,03b5136bd26624c1dh,0794d7080d2960baah,02ac40694d84830c6h,03d88bd40bad33178h,0ba491f05b8a62077h
 dq 095c941b788521f2ch,0777a0ab1102b3c31h,0572914465b621a88h,0f8887a093a3c0aa4h,0ae87c862ec678e69h,0f5ac3259c0763d70h,0c97b4b30f2b3c2e8h,01a9bea791f3ed257h
 dq 05b6606e70bcbe2bbh,07657570a47986a90h,062d85721b9371a3dh,0559ed2b1fba7f3deh,01b8147100986ba8ch,0c9037230a3e6a5c5h,0db02a04a73bb0caah,04b8c101bdf3c17b0h
 dq 0092e38f73f988d42h,0551f70b2e2a97237h,02333d1793238cf5fh,0844bd76029c28b80h,054737eb258e48c8dh,0ff991030a829aba5h,0fcaea7d7c8339473h,06fe15a94e8c2daf1h
 dq 0bea79658de6adad4h,0512d25fc716807f9h,0dd9b492a960cde2eh,054b2fa1823da329eh,0e8ab1e6b93fe91bah,01de912333798e226h,048a64eee3c9bc621h,06caf68bebf85d86bh
 dq 064bee7be6b21ea73h,036e19c5497cba1f4h,07f952972572b57bah,0f4d6bee07093196fh,0dcb797d83b53569eh,0d7ca6bf3f45256e9h,09a73157015a57025h,0679faf0d190ce257h
 dq 01b6f6c1e997c0ccbh,003a97a5e817a79e8h,0d0f808068b9f9290h,09db982c7a5fbe6f1h,0e7fec8f02a9be33bh,0b761129448251393h,006f19556fab3c752h,01429c53b0061ef67h
 dq 0cc134729f2aca317h,02ce4b522a9668c14h,09c1886abcb5b9099h,0c17d0c171c6c0d10h,000744867b0fbf6feh,03ec04ef6f7a7237bh,036613a3bcb08c27dh,031475cb2d37cd782h
 dq 0ada8e41e79feb630h,0b4674d6054215c0ch,0e0ed0a942f30f73ah,04a45fcc34dfaa24ah,06ad5f1902ee176d0h,0a20e54565347052eh,0a8b1913aabcd78a7h,0398363ca6d48d5cdh
 dq 0f57076fa7efa0ed8h,07573a75340323915h,0f4f9be39e8b8964ah,04a3053e8a1f65f52h,012156cf4b9490ae9h,07162628489e631a8h,0e686d87b5a9bb232h,07b987b5dc77d2ddeh
 dq 0b6ed09dc9809fc7eh,0870ead7e55df831ch,033240b2889f9faeah,06ab4b52c2f199dc1h,04a5a5212f0552781h,0af456670326a0a33h,099a105773a583240h,09098249d2430aba4h
 dq 01ff71b67f934fba9h,093175c9efe7a9311h,08b27059b9ce768f2h,0f9d53786478e9776h,0dc928cbb8a182026h,06f0ee1f53659bc31h,0e156bf7433a195c9h,07809477f62f97482h
 dq 065bf6cff22ec7641h,03badde03a9f15878h,07326a1b80ef00ffbh,0b311266d0d2c299ch,00b3484c2a310435ah,0f039c5b51a92cce3h,02b826ad0ab2ed706h,05cf0861af78cf302h
 dq 09e8cdba86c8cb28fh,014c5a0c0ef994db7h,01fc5c576b6e79dbch,04cfa3906bc678c6fh,0c48b77e14568a29eh,06419da6123a1bea4h,05db72283c792b69ah,0fef1a3d986eab731h
 dq 071b2a1195bfe1d07h,0bf2ac736cf37da34h,0806a99f284d112dah,0c8eec331116c45fch,0432c86641db0b60ch,0a182c69698726e28h,0d31bbd99596b742bh,078fbe95747837d1dh
 dq 06ae2ffaa706cf24dh,0279bbcd8845997aah,072a056f50d8b9446h,055df862c1ac02525h,022453ffa119a5243h,08fbab88c41853e84h,0bd0b792efcb0b7a4h,03c1587f0c86dfd21h
 dq 07677c9570cb77fd7h,00d2af0db4d1603beh,0e25e8089e3cb7c18h,0d8aa318a22c9ab22h,051cb11cac262aa4ah,0c9579ecab82950b3h,0a860cf73d38717bch,0aad61b5d368de3afh
 dq 05aade112ab8d8ffeh,0807390f9b9975049h,0f89e0a7fe684be79h,0144e5201ee3bf2beh,0b51e447281bc106bh,07d800d1b06e4b5c6h,09cd86312f56ee571h,0a9f461f3c0a157cch
 dq 0554f34b14720a0a2h,0b8d81caa71f1414ah,03e1d6ea30f3c14a2h,09136f409a7d3bc50h,0092c8bffcb6fab31h,0623b3befdd080b85h,02ad3be60f19c9106h,0be61e5ebf492509dh
 dq 029199e5718a3ca2eh,022960dcdc10f07e0h,06ff1ea15d753fb53h,0fedd1eb505cccf56h,09fe7437aced0acf8h,070ba4f1ee7f31642h,08951ea20941778dbh,0a037b9ccab7df5d8h
 dq 0d1d5026744a2ffa7h,095d3e932abef61aah,07e5175e3687c9c3ah,08f79bdb2e71aecbbh,07efc62136d7ca992h,016d47a5ed9f3de0ch,083cb552a89fc2bach,0f0cce4aff9249110h
 dq 0750953a0d23f9d66h,0a56a7bcd2fb2e073h,08056d1535682ab3ah,04a55992440fa9b9ah,0df09c1e0b7411b90h,0b8769bca36607b12h,085de2cc97a9e9f90h,0a7491f056ca5b8bfh
 dq 0f4acf2d655564af7h,03f9580cd5f8beeb9h,0b038df0486eec725h,0a2a0f180a29ced5eh,0e0c681cdf71f5d69h,08f1ea96271341df5h,07d5ac251c0fe8e89h,01ccabcd63eec3727h
 dq 085106e42708d98bah,0aa3ccc35026b86adh,0e13b4b8fcdb01eb3h,0f8133cb7bf53a730h,005595a9210780fe3h,043c5f5fd8b37c603h,0a375ee161cda9f96h,077a3dcfb1fda602eh
 dq 091f69806bdbdcad3h,07b56a081b3717b24h,0a778f04d7af84349h,0863f7294d0ca6a21h,03c1e0b551ba2440ah,085410fcf31aa96a0h,07ef724f5d14ed80eh,0e4b92b9306e42362h
 dq 0293c8e873466813ch,092a5a0b86fb034ech,02cc397b59c78f348h,0194c79cf38a52ebch,0bbf8d5bfb7ee5d00h,01f90f37af4be8417h,074c04995dda4ca0dh,00a154f4aff7fbb6ah
 dq 0465e89fa13b80cd5h,02e241f7b7198bfe6h,0cb8967d29f87de43h,0f51d33d42283aae3h,077afbd488fc4ca1bh,005e115aa1485432ch,057ac677eb6c5ad7bh,0672c137a130a82c0h
 dq 0a7bed7b59bf3b4eeh,0b2b71a11ad926237h,095f9a44d427390f4h,08d01044f548e30afh,0e8a35a9e86bae869h,08543d5bdd83e15dfh,0984aad6a9cce5d28h,0a0edeb414b0b911dh
 dq 0945c355e2451c6b5h,0acb60cd285f3f730h,065aa8b14b0af2c37h,05c6a2c34d3481650h,0aefb6202ff6d35c8h,08f738e6f68acadf2h,0fc83becea40be3beh,0fbe0c26791cb817bh
 dq 0b7ebf14893f0d24bh,0db38f7b20f2de837h,0ec7f695a66bae4fdh,0d1c6abd7722eabceh,000000000ca268d12h,053b9e86bfc1e9966h,0158cbaced3cd578bh,0eae74e25ade9d0b0h
 dq 026797d28f84355a0h,05ac93cc8b0b78712h,026cc7869ddebe658h,0b192dbabb84bcad2h,0870f789de69f53dfh,0af0632dd9556d93eh,00919cceaf5124c46h,083e82188ca5bc681h
 dq 0e8c23a2367b60c93h,0d8ab25442f5e838bh,0cf2518c6c2da64b0h,0c9c515617300f6b0h,0ab69e8f12b7fc95dh,06fd9d45c695604c6h,044ec547e2691e3fch,0904dd3b97c660837h
 dq 05833c058f6f12abah,0e0bd6f0d2f20778dh,0aa183bbfd421f907h,0f7d6915d8def0a25h,0c35383827c5e53f4h,0017d05676e70b994h,04889b1ce5f386b30h,0aef0016189bd84a6h
 dq 0d0843ae4406f95bdh,06b6f82e0eb39b4d2h,0116ddb6a2aba23bdh,0dd5b6a8d150b69bbh,0023b463535cfa7d2h,07e65d0442ae60583h,0ce8164b49c613d7ah,0be3fd38031785dd3h
 dq 072803bd8ebd655a6h,078982b8c93e8ea0fh,0eb0ca8f41a80d498h,0d4d50fc183c01006h,09312c26f93b8ea43h,0c98100ed45b07e9bh,02262fce3dd86b971h,0769aa76fae255de4h
 dq 0e64488b943497c9ah,0c11b8fd1aa388af6h,00296540d4fe3bc1ah,01b568af2b842059ch,051191eaf62632250h,04170d30f79739f59h,0fadb0c2d57208714h,048915e98a34f4bf2h
 dq 0ffb4b95d4eecd3bah,03e4981ae741915e9h,055ee9b31e88742aeh,08924aa0f6ed011a3h,04b9a8f3ae76df1e7h,0f20a0c80dca279cfh,07be18c04736ae0f5h,010d8db3ba9c28dd0h
 dq 07b6918ef66407998h,073ff2f95821d9630h,0618cee3ff6843f75h,080f2c964d08053b8h,0c20e306a9da5bae2h,081a4d9dd205c3215h,074e04c88615f3b33h,0657fb6a7e567d568h
 dq 0116d1bed0323152ch,0ca6acb3db488213eh,02a1a7f7eac97264ch,02ea9cfd672714212h,0412a53e5027a00cbh,034ae49576eac26b0h,08ee9f72b7cf1553dh,074e32dce1d332511h
 dq 0e2c15dc1555d23d3h,05134aec14017ce7ah,0123c96adb1fdd9efh,0330ea8747e992fe4h,0c4154a3e9e762f4bh,04f83de4c896812bfh,05584e83ecd3232e4h,049e7e84751fa6da1h
 dq 06a296a9e7e8336e3h,04e3158066de92580h,0a430eb4887ecbd82h,0aea8c731d2987234h,0e378e2492c7b3cech,0f3508b0de87eafb5h,0ca2478e158a1770ch,0ce85096a4549fd71h
 dq 04acdc5f5938451e1h,0826ee3c1e3ce6ed5h,02a241c73d25bcb37h,0bf6e192ace836481h,0ab507190addaeed2h,0b7db7d115e165520h,000d983d448ce3c6ah,0d4cc96a1d95e98c7h
 dq 0ebc8acd4a58d38a2h,0fd26daa6644e5393h,0d586ab4a22c72414h,01ec35f8256aba5b1h,0d34d5210d097b8ffh,0d1046c9ee467f7cdh,0b93005d0de5af491h,03f5c8e4579cc8394h
 dq 0a91595d2e5e3ab6bh,0899feedd5cc88989h,0c745530b6ed09bd2h,0eef1761d0ebd3d0ch,017212eb20d370998h,0cb98d56e79fa1083h,0a6a3c8f0fd220b4ah,0c44c9d4812045f31h
 dq 0a9764e6110799a9bh,04c912efe4ca401f8h,0864c367612bd11a6h,04afd5db5104dc0a4h,0b6ea3bbf606873b5h,09c04a4baf3b78730h,0bda0ac21ac99b45fh,0a00a6b913f81f4c0h
 dq 0a1890c077ae82fa2h,0030e4936e77ab7cbh,0a567b1f0a58e1d9fh,04843c8ba7bc86fb3h,035fc9d26f47abf82h,03a85f0ceb0dbd019h,0349696546bdcc0ebh,070d8d25d40a5b641h
 dq 0182f6a0f8ae2f598h,0d11aad4923d9f139h,0e2d057275ea7eb48h,0ecdac2ade07fc6a1h,0e62b4bce4613bd44h,09b682443cc863c73h,0772e5d411dbcd56ah,0df3806946e86a7f8h
 dq 0dd72053d96104a50h,09f2dcf6aed58713bh,0daa8f7ec5e5d53b1h,01ea7eb493955c287h,0286955ff0adda51eh,061be075c7f1f23eeh,07fc4c9dc540172a8h,01e986fcbff804ccdh
 dq 0e9df31022bf69d24h,0db8dea460e7d02eeh,03a9da679ed00d36bh,0d126343f1bcc4109h,0f4a5de3ee4575c21h,0596499652615b4cdh,0f05fdb72ebcf5611h,0f5832f8e1a1c7a35h
 dq 06da70900a08fcc88h,03a5c3b4f3a6e515dh,0ec293aa61ca5103ch,05f1068f52a1d0320h,0fddfd07a45e21bdfh,01bf95ffb27db5aa1h,0a8bb02bd5c13f7a4h,0c9ca2f892eb6da11h
 dq 047732d1a87fb79d7h,09a2548319edb17cfh,0f87d7226f53934edh,0e3400226a458104dh,098880b65a6625ad9h,085818ba700b75443h,0c1458fd5ea4f6a82h,01b69fd32ebc1a111h
 dq 0667f71ec7c1ddd4fh,0cbb3aa895a780f4bh,0da257c9dafea14b3h,0c8558de670a3ae69h,04ef77764188bd051h,02ea43850e815ad7fh,034e9ba0db8d63729h,0c1c7d37327c24ec5h
 dq 04ed3da828c497328h,025be6625d9c6b7c9h,07289c382dd8ece21h,08f8a363e8d1979d5h,072de7fc03971fa58h,0f133cb798549cdd9h,0138e0a1900c730e5h,01b1b74e413f0da80h
 dq 0a4d68d49f58b5e5ah,0de3ce283420d6495h,030ccf5a6d977627ah,0a8f18f8bec869ba7h,0c6ced2217b2f33f5h,040dd5e9a6ec38369h,07b83fd06234edd63h,0f1241a3c2999436dh
 dq 07fc3b88a71331069h,0d0ba5c64b456b334h,040e09ede3ed2bb8ah,00ba7ce70b693ee67h,0b5cadeac62ca9644h,065b5b956c33da347h,0b72f4e72d6e1bb4ch,0cfa47c65266352feh
 dq 0a4db8f3a88d2c876h,089c73bd2232ef3bch,01a6a7105eadbe352h,0a5899ade98af13d5h,070d6381953bb6da1h,0255ea291373fa28bh,004e1bba4be37b49bh,0dbde573a82c939f5h
 dq 0b24bb00b97d69277h,08033aa3a36470121h,049baf8c9fb021420h,0b93dc68339519f16h,051f87fcd4d958196h,0b0c4000bd64a5ca8h,08654fbc23a85a1ech,04331c48f7217953bh
 dq 00e74e31a608bcd3eh,015fdc4c1ba73ecf9h,0f42f037fbe44a7e2h,01dfeb53354e3e80ah,03e48020f9624680fh,0e756e74be82a0288h,02007ffa4b5862b1ch,04481b387695b16deh
 dq 0bfc12e9bd158a4b6h,06e8bbd441bd4bc20h,0e8e0de8f4fe8197bh,08734fa858ba45e85h,0ca2d10dcb03edfd6h,088bfa1e55948f11dh,0b1f170644b175076h,0d192e6998c29e97fh
 dq 0613d4edc45c241d4h,0eebd4d5dbae99322h,0950dac2bf8b24000h,0d18b15cf734f0eb1h,0b3576fc8db03db5ch,0f3dfa022a2042cb4h,01833fbc64b0eb01ch,0ced29b28ace2f0d7h
 dq 06a5ee83d4f41728ch,02e53fd1a55e6dbdeh,0cbd9fdf6628eadc4h,0877bef7812dcd58ch,027cdb902f351fc4ah,0d10ba969182fe065h,000051c04a2fcad6eh,03adbe4fff1a6f01ah
 dq 0528a5f6558691cefh,0e05bda918ec49707h,04b2dca90621da9b1h,0712436d315278e70h,0eb459de6638bb6f1h,051ad34355ea992bah,0a2cb2143b4bf3648h,0fd9b6be73fcd2faah
 dq 0ddc80432be858493h,0af6419c6ea2d7e49h,0b71158f3179d2dcbh,0761bc5245337bcd6h,0bc8541672dad1342h,05695273d0838bb72h,0e1ad7090ebebee79h,0eebf029b40ccf3e4h
 dq 0d0109977352d1399h,0685932d3f488d1d3h,04d7ac5ecf73d5549h,070b4d8f8138aa29eh,057dc331a7f877621h,0907b8d4e211672a8h,0ea23424bfa5a2f6dh,0ae717e9bc6739579h
 dq 028750040181e6a27h,0b8c263031e152df8h,060976d573beea8efh,0e371801208ba75a2h,08e3647a18de4f33dh,09710370b39a80e43h,04d02fb8f04c1e940h,0f21f79e7d2284542h
 dq 0470d9ded94cc6712h,01a40c2b6531f8973h,075c90491c7be6455h,0452ea1f09dbb9407h,012a23fd16b6a3830h,03c14349678eb53c6h,0cad62fc0a856793fh,0824758cf63f576ceh
 dq 0551befe4d6813d41h,098dc8aaa613b33b4h,02a179e8e2f387f36h,04580758ca4e7b93dh,0fb06000000000000h,0bdf154ec53cbe831h,0c2f2a9c8fd81e110h,09bd1bdffa033ea78h
 dq 0a044481782e2b831h,094dd639ee5a8245ch,07523025991e50954h,0bb7d9781784d2ddbh,0516317d60e0d29c1h,07bd59e20ef46b531h,0b3ae4815f84f7239h,0518b784a71369c5bh
 dq 0ad4f876f90c1acb7h,0a55f1cf3b2d6c2deh,00ab14f6345a0847fh,04b30246cee16bd57h,009eba6869c424117h,0e4cb7f97af31a067h,0f52f2089ce6c64a2h,0b815df03dea552ebh
 dq 06d224a56bea26af6h,0161e8010247fa602h,05ca4458f1d87e4f0h,0078be954b264b38bh,074dfd56e6fe0f2bch,074d5c6671d807997h,0a3ee33bc915969b0h,014c01799e4f1e50eh
 dq 01b2c50716afc3d78h,0b8561e288197fe0ah,020381d0a5ea66c9bh,04bc4970326835e09h,0bb42d5f172476e27h,0f631c46020274bdfh,06be47abbe71ac144h,036279e1a7d7a48bah
 dq 0f52f53175b6b83deh,046dca06c0329a165h,0e8a01f57b08fe5ebh,0ffc7016c61d354dah,01ad1953e836ccaf9h,0aa6da11ff2efd510h,05e202f735fce73a0h,02d708071b97e8b72h
 dq 07f1ee20c42824a52h,013de923a0f7e6143h,0d27a61f6f09c58ach,07f4cbaa7495c2442h,0a5ef8cb9cddcdca8h,0ac05197877ac1657h,0bda2250080dedf8fh,0c95da9ebffdff7c3h
 dq 0de62516c197d0abbh,0a571a5e4989a14bch,088ac095f8d82978eh,02ac39387ca070923h,0707b37ac51d87736h,0229676ce00b68ceah,0a510ffad451a7044h,0843440349d840bcch
 dq 055c3249099b4f792h,084e09acd39d75820h,0c7742779e7db8a05h,0f2f79ff1e7094829h,05aa67f8258052eech,071adff967108d3c9h,06c1b92e6040fcb21h,091929267cbcb5042h
 dq 0e269702a40cd74f6h,0798fe9311716cc5eh,0d408f8add8d6ad61h,064062aebefdb7756h,01079771c8bef50a8h,022b06dccac732864h,0f59ac9e0729ef3bfh,0db9509109ca7465bh
 dq 01aef94dfb7d30c31h,01eaffe4e5e67e57bh,093d77a1560a4a316h,0c8a3e49e2a2fde47h,0f26ec77e2c3a8cdch,0f6970a545bb7a003h,091c6577412320bd9h,025c787e97836931ah
 dq 0d18c73c04875456bh,0824354ceb0d358c4h,0f8356425db9fde89h,063d97736e5a64766h,0c254ae0b741040eah,01ca35d8ea4689d93h,085321f1bb2d071efh,08179adedde963897h
 dq 0e59aa9da81e62ec8h,05b8ec6cb82c7fdcch,05da116edbe0d9159h,0f437d60337d39da1h,01f6a61d94513935ch,0987c8945a1bdea44h,0e1000b1ab2339f54h,04def667249bcc87fh
 dq 01f2d0fd6636bb818h,038de7d5b5f577037h,0e6c6efefc86068bdh,01aebb1e1815e5c48h,096b2018705063476h,061f894e6a40ad3a3h,0f4a08c25bc151374h,05fde1c61850bb07ch
 dq 0ebf5a20679dd647bh,08850362089e8be23h,01d2b6d02e8a1d1e1h,0af775eb032b48dbch,0ec26518fcf590096h,0b84e94c12cec00a5h,0e0704a9038dfd924h,0a024771583937244h
 dq 0dd59126dd3cfc74ah,0cc756c5e51a5eb60h,011936f4f4d043d37h,0998d4d57c7b2a854h,04776ae2b93052ac5h,0288cc3ec99619b52h,0a816968d6bf5025eh,0c6a4c9a1534aa64fh
 dq 06ef7235b750787a5h,038d33ab703afec9ah,0ad29384b020ef70bh,0968fc941899d1115h,044b997a4d15b437ch,073e694963b9bd906h,07f2d2f899cc7e4a5h,01afda2e4eedfc0f5h
 dq 0a884caa61a6137dbh,0c8a32c497e773f57h,061738f971091fa1fh,09bb1e0a1a9afc39ah,03c58c9f5503a014ch,007c2583b4511cd1dh,0344b00d4cb1bb022h,088259afb23526cb8h
 dq 017282797830d3a7eh,05c61b0f37f6ac193h,0f34db171ad26a653h,00db61a53155e347fh,0cdc7cacd4b815329h,03fe220868fb79728h,08ed5ef33a1fc0157h,054708ddf7f02eda6h
 dq 0473b5677f9c421f4h,001da65f4bfa3d15eh,065683f721627c917h,0c0f02c494a379ce3h,0b6bd4e17095310ddh,082150ebadb363b10h,0840dc3e51c98261eh,0318efe91b8032b82h
 dq 079dde4b8bed5cc20h,0096baa26c90b6edch,0565f561a905b5b93h,093bfb0982835f079h,09056a5784c4730f4h,0e0ea89040b4d213bh,0bb60937dbdbe6ae6h,0784f48014f7a0b09h
 dq 0b388d697dd34266eh,03bef233b5dcbc753h,0f5951f1bcf1cf724h,0b752ef8b1636242dh,088c15c3adfd29d57h,019e6575f9f40f092h,07007e512f948f7ebh,02500301a657c8e67h
 dq 0bd1e49ef38c46e7ah,029bdc40096ac17c9h,033ba650651c68b41h,0cf977917918d77d9h,0a78cf6fac8e567d2h,0831511f338910f31h,08a9e189a31476fdeh,0046e28951ff0e2fbh
 dq 0610305c933c8e53eh,0ddd1a535cb775e2fh,0a843a690edbf7693h,07993ae8358412a0dh,0a07f885b6a46e81bh,01e47ff65ea85ea11h,0be2f75a535076aeeh,01d9575e2321f3cadh
 dq 00aa361a2da8656e9h,0d75e3bf23347b0dah,0f08fad4d82006544h,08e809ef9c792c204h,0671d991bc326d8fch,0fa656ca427518f16h,0f21c6b4fcf0de259h,084540a92f1c6b16bh
 dq 0e3cf45a2c4ef9d41h,0cdb4b4b3ad56dee8h,0cb1da8e93cb10dd0h,0a5c419cb8c5355e5h,07c00c8079b90315fh,0c0763dd86bb0c637h,094bcf1207f8f43cfh,00ee0ffc6883ca567h
 dq 0e8c999bf62dfd008h,0d04dacd4169d2dbbh,00083ad80a350e638h,014219b73bdc02608h,0279bbba1f8743cadh,0aa27815a5bd1c24fh,0436568e680c0d280h,092bd60db405bfd2bh
 dq 006f293be3cf6f2d5h,0c8dae0ed5870aca9h,08267e4e246f0ba7ah,02c3c1c9827a64219h,064cbb318103c4bf6h,0595dde810a7dde37h,02b10b03385617f80h,0d73ac7657bb7d039h
 dq 0afdbaa6c13c6f017h,004f1092ecc0f32e9h,0a312e26c829acc7ah,090c088a79652c767h,080c4ef45e12d5ff0h,09205777cf86a8c33h,0d4be8bbb04a1e8cah,007c011b630a89e41h
 dq 001db42361d737798h,0a862c44570200824h,0474dffd69fb1462dh,087970a38181feebch,015da25d77809d3b1h,004c2950b9ac9bffch,0a8031a5cb7bef862h,0d7a6d034ef1aaeaah
 dq 0d42e4637c69bd17bh,0ac84b890e3e00966h,0e626adab36eb4e52h,054f2b09caecad9a9h,0d8d3396c5fa37137h,0586019ecab803f56h,058a604d81f6df824h,0af19f6e66f9ee17dh
 dq 0436c061e0c945d0fh,087b19cc3172f67abh,0a4be07ac4b166c53h,0daa97f1cc1d4a1b4h,0bf76734696dfb198h,016898aef310ab5d8h,055daf234098f7004h,06be84b5e0d89625eh
 dq 0cf0de4dfc8df56f0h,0941aa99b022600a7h,0dc3349039a6721ddh,047533b97c2251fd7h,04dcee917f54d2547h,06cbb73396195ef0ah,0e966077054e5035dh,0279bae30a449f8dch
 dq 047b9d6350ade3ab6h,06671cbc3ffd2803ch,016d57e5aa200d77fh,0f8cf62970db79a24h,0fc87e579305907ddh,0203ce789171b350dh,0c0b96517b6012dbdh,08cb5186dfb51494bh
 dq 0e7abbafa7be1140bh,0ddaa4012d36caf17h,0c3ca7f6dd4ae5302h,0c499690dcaceb705h,03f9e4fa74e2c530dh,04b84732e818a69e3h,05c9f1253012ec059h,08f3a01d34d635e13h
 dq 07a84640c4b98215eh,0000000004711f946h,00131cd9f7c300000h,0598c19b629229c4dh,06de6bd0aebd881e0h,02b98f26cf58e47efh,0eea7691d2bc07703h,0ef8c1351823cfed1h
 dq 0b37af3734ecaa72ah,025c817b946fb84c9h,071b3e8b487e4b99ch,0320221c52ff8969ah,0fa17927985423e45h,092f7a00a9cad1486h,05db3f4a968098c00h,08fda1942914c85adh
 dq 05766c2f46beeb381h,0420247a65b8b9b7ch,0bb0b13d70a41c65ch,0353d2149c1e02bcbh,064f6679d1b09e550h,028c19ca60e0a200bh,0b578107988a3b8edh,009a01189ca5b30e6h
 dq 00af23d5454c3adfbh,0b577bc930f1bbcf2h,077db8fa909893902h,0c146629fe1ca407eh,0f1b2dc1f6a369426h,0ea0c5be4fb1f5a93h,0c3e100263fef08e5h,0722dab009e61afebh
 dq 0072dd57178e5b253h,06c41eda093f69585h,040d406f82ff3f018h,0bc5d3ce7c94c773ah,01c7d9e4627831df3h,04226041968914113h,023501e3cf5164a9bh,09cef01b598198719h
 dq 07cc1ff87aa4244a6h,081e20ae3077cd0e2h,0473aab600570c0b5h,07bd00c5f6ca637ech,04674dbb04eac6e9fh,0c60d8eea493893e5h,07ccbe1d366f02b0dh,024b0e100414c829fh
 dq 06723b00a2a43eff7h,09809004fd39c233dh,0facca0d85c625dc2h,0f59f03c01de83370h,0709fd3cce40b92eah,066e21dd510da9911h,08be7fffc504734e7h,0319719fb2bfabf8fh
 dq 058bf64b6e5fff94ah,00a8fe954d4198696h,046173cc0663942f5h,0275d6f2d39020870h,06f61803f3bc7acf9h,0bd43125f1dd7f152h,0e5f52ac1265913d4h,0266629012a93f73eh
 dq 0701caa59da279727h,06677e5e6a79b5ceah,0b196221079d06971h,0fa95097b20350faah,09de73874a5884511h,008a26733308695cdh,02da06663a90c9031h,003696af0497403a8h
 dq 02e32a9f22e4b2aa9h,0bed6cad9aa29f8e0h,04998b3cfed3805bah,03bcdf4aef2b3a543h,001e3da4445e0504ch,00f3756944c4e1110h,0952481ee65a14a45h,00a7072380de98d65h
 dq 0938f949ff5abb57fh,065f1dd55bb958846h,0ef9fef69a031750dh,0eaae6b5a08af6ec7h,058dde06d50fc3e0dh,09451233e6d387172h,067b1880b57be6429h,098ccb67cba5ed422h
 dq 0c33705844239392fh,0a42326f97db728fah,08b0922bafbc18471h,0a97a8b44b802cb67h,02a4af1e23486863ah,01a8c3dbe85d52707h,0e8b16066290fe852h,0d00289722fa5903eh
 dq 006f5bdb4a01d60e6h,09faebdbb5522ad88h,08ad0d8fa32616c3fh,00ac3e6088abcd2b3h,00315176df4133c2fh,024ad7a481b97a525h,0e5c082b1a1032b38h,01433bb9397b33991h
 dq 0e246bb5191c05d3dh,00022abcda8d580c1h,0d13ef8ffc0833e6ch,0e0e765f0a3436c9eh,066312a71af9277cfh,0a1e6e4aa1a56632fh,0856a027e1665f81eh,0fbca137bbb503d66h
 dq 0d9283944011cf081h,0f98c21da884aa2adh,0f5545d40fa23d7b3h,059f930f0c0740ccfh,0c444744119d89fcfh,0394508a9ba3e02a6h,0a25d2fd77420770ch,06889d3b97ef9a1f5h
 dq 09bff6be0d6cdbc21h,073d35884d9c39411h,07bf40d71fefccbe2h,07a4f43ac9d109a91h,0d4ef2efdd48fb9b9h,05f6a5dd4009e99c1h,094467340c643f4feh,06ae2d240e93b0311h
 dq 0f078c768e09df612h,06de81a63fa4dcadeh,0c1eeb8130fd6c39eh,0c2155956db0b7570h,06011551c17c4ea7fh,0e34019e19d7258e2h,0721a495ab3f0148dh,0aaf66128de038762h
 dq 0d399b07613f8daceh,037a5eb699ef212f8h,05f8a1d24c6902d76h,08ba776053d1821dah,03e1d854359edb9dfh,0131862a5a4479097h,0ccced234f964d661h,056080f44d5c5800bh
 dq 05c37434b1ac786b2h,0e3cb5cdd536242deh,0ad87f6a19766974ch,090d7b14a76651219h,084784140cab533e1h,01806e70ac2ae1a5ch,0dd30169fa97bdacfh,0c66ecfc559a080f2h
 dq 08056c54f63144dd5h,0e7004ed2cb966d99h,0aa4e3a096e7946cdh,028d95bfccf98fd17h,06d110db9394de79fh,0404a4ad9861dfbdch,052124e26bf39e488h,04adc7a4f9f2ed897h
 dq 0aef2bd71b8846812h,0966654e3975daffah,0f678c6e39f6107b4h,0ba511edf22bfea55h,01a8ce27c48368b5fh,0737e564be0da6dffh,00b07b8ebc6376112h,02b95f2932e2dddc1h
 dq 0cff03c9b8bcc8e8dh,05c6f2165ab8194b9h,07a79db94c2b55db2h,0c4978f2c530c7a3fh,0c5bc89c2a6ed75ach,042b0aebcd530db85h,01142d497a9073baeh,041ea24ae3a0b9adah
 dq 0ffadd1aedcb78cbdh,068209773b338f196h,0bdf55248e4a604efh,02f381d15e6b343efh,0722202f116650d8dh,04aeb7d28ffbb96adh,0bffb328261bffc6dh,052e641adc516b54bh
 dq 07117f7c36b4e141fh,06064024d209ab00ch,0b118df3abf2e4eddh,049fd5bd941689db7h,006a9b063f3e8e00ah,0ee90084f9c541b22h,0c92bc2166f52cb06h,0f523bc737b5f749dh
 dq 0dea246bcbb746f67h,02aa27ad646bed392h,0342cdb9caf6904c4h,06b0310e0b781be3dh,09e6b0dc71fd72aadh,0e5eefbc54d5f6288h,0c4a632c58594a871h,0d32b0a8716618e61h
 dq 05a5a2061316ef2c2h,0d43a9974759902f3h,0ccc03a8cbfb7ef25h,05c7fbbae5499da2ah,0c2286979c985418fh,06383566efb4ce17ch,06484805ce7a2787ah,030c127e750f2a093h
 dq 003162752cd6c1593h,0cd6dc6fd62c35d5eh,0c84cbfab4de1f5ddh,0f1942b871ee8d1adh,0b34247c10cb8fe90h,065ae2bd07a9ec103h,0786a6efbe1b12b37h,0c37cd5658ac5d54ah
 dq 0f6520b82716a0e7fh,0bab34febfe862fa9h,0d9f8e688873affb6h,00e660b9c6c2af0beh,0317e36e23cdb12edh,0d442c1ebc827b058h,04f600e65459e979bh,01ff4f49266ab76f8h
 dq 0bfb9e9ce1ac16b3ch,0b8ea964e56ac1b93h,0153708ca7991377dh,0fc41ef5dffc753edh,07a7152870af8a506h,0b4cb519d8e7a7c1dh,016baee3db9f8515dh,0187880a93c6d3964h
 dq 0e51147a629ae4536h,054de9ba33904e72fh,04c73a54e90dc3993h,0cf9d49b36a5c7855h,050e2100cc00c2242h,0ee85b22e01bbde54h,0c6ac6ec39c3c458ah,094fcee0cf0cc37e6h
 dq 076743524c52ced21h,00a663958ea162a2dh,0da122bd5b1593fd6h,02da45815e6d02bc3h,021a95abb4d0cddb7h,0fb7504cc51903859h,072170dc99fa9787ch,04f2ed21a6b2a5b75h
 dq 01cf22768e8b0110eh,0313d82ecf101358ch,02505ae0d0612faf2h,0967ae970da2ef90bh,041b74c30d12f8289h,0b2ebde99d77801eah,01e30179b2d4e01f7h,08346e06c99fbbb23h
 dq 055088e454d6c2b6bh,00307955b22319b11h,035c6d8fd59b1a762h,0733cb8e9c15b6572h,0d7ae4ee386759f46h,07dd0f2022d4f1086h,01ae45bf878fe9c80h,0fad17fabb246fa9fh
 dq 0fd62dd33d1233fc5h,0a7e0e56b4a10ad8ch,0e52a2e7cdb926d74h,018c64a8b859b0859h,0c92bd9ae6f3a6643h,0b643f5781c89f5c0h,09c81aaabbae07aech,075eb2501d63dcc8fh
 dq 0755b6f83a1bfa918h,0736d86ebc252ea64h,018c321b2c7d1f8d2h,03b26a561c98fbafeh,0de78361d3a1da88fh,0e797aac27623d2a5h,07f4af6a7315bc5e1h,05084ae3b6d372e53h
 dq 00300000000291393h,00fd51479bc657933h,060a9994e71723596h,09732eae84ff382d8h,045ff2c3c30485235h,032d6b6ddc7c3a3e5h,078a5b0713571f024h,0e63496b979a5b1b7h
 dq 0c4d3d4edf8ff9c67h,00d32ecc294f3bbd9h,0038a4f19818ea5dah,09fdd99ff252ca881h,04b316a77fcc36aaah,059be91cb6f5c3de0h,07289644668cf7c72h,0318f27e6b1a612f8h
 dq 036016096a00fb2dfh,08a4dabe68a646e84h,0d2d3ca28b8d83846h,00105854aac2e790ah,037e2a94b29ed92ceh,0d6e5f811aa20aa1eh,097410108ae46a2c6h,014383e29eb613221h
 dq 06c749d7d0564d83dh,0d9af1d873ae34f78h,0c853f4d562731fffh,0a803bf5a61159d3bh,0ba3f3a2ca40110bbh,0487ea4156cabe2a3h,0c1bd17a49f3ff842h,0e265f05823c3c606h
 dq 02b1d5840e09aa1d7h,0f9a6b92be7688b63h,019eca719817f4718h,0b5b7287241d3f5b4h,0b79142f324704029h,0f2aa387037091261h,0f2e1f26ea49cd188h,075d3710777425967h
 dq 0db69680b099f14aeh,0c2be18dbfa53d495h,06dffbc19212914bch,0a14b76ef1470bb53h,0f8597150c96365a9h,02e81cf744746bdb5h,039507899d10381a8h,0d7aa4dc56e5d0403h
 dq 0ca646a25b05c59ech,0a621a79ec658164eh,096f4df32e84aebc7h,0bb14c09943d7e8a0h,06a1e7a5ad8421276h,0c3a5511a771faea6h,0775731a441abeb97h,006db702bc1677b5fh
 dq 0d2b911516872f7b0h,0bb1b6432168106e6h,0f2bd4823b89f5f20h,02f09804f2f6d2f68h,0c99514e1f41276b7h,071235fcc2800c7bfh,0228143ec77023babh,0f45788061ccb6141h
 dq 068cf874c575d1212h,09ad6df49fc345887h,0f7ead3e9d374b724h,0016868969144b9b4h,0bda7bb08765297d5h,0a9a82300d63964f1h,07c27b82073212ef1h,08ac190e7477a9a48h
 dq 0ea25069e98371f14h,06d52f9c11cf52f51h,049abce10e88d71deh,0177db79e1c75be49h,0de2113080a0c9776h,06c78809a6e48cee7h,0c11cf1b63325c958h,058b7b1fc245a9b32h
 dq 00f0d00263b667d2eh,0525f6c4acaf02d5dh,0fb776ec9a0be525bh,030624e8667497c20h,07421dfb8d8d4022fh,093033636dd58e3d3h,0b393c47798693f10h,00ffa6c59c4b8fcd1h
 dq 0514e3243bc6d2e97h,081daececb98904feh,0cb4f4692e5d3c7b1h,0a1e859c3d306b272h,05700233a98354defh,0ab8117cb4f121542h,0581d93e18d1dde94h,01fc4b01476da5e8ch
 dq 01d49340ff508a92dh,03c03efad9c312a6ch,0f3d581e6cb7c2b5bh,0bbac0f49401b0710h,06f7b1185e78be496h,07440623c2750ac78h,0767570422f0075edh,08f389f0ffe1d4c88h
 dq 014f1730ac5d1c080h,028314a7b82ec7804h,03e9658f57ad02687h,08dc1be43caf1ff83h,09937b20867fd6c93h,0f4ef92ad7b8ded87h,094347ab9684cf498h,04f073cd2664b3046h
 dq 0230c8484dfb4d0a3h,020d18b42ed5c1f79h,0250f6956f3de279bh,003e84a51e48b790ch,077e395660542cacah,02e4827b1347f64ebh,0f3cfb2c1f69d09ach,009d5b01bc7d41211h
 dq 0225e8777c836adb1h,0aa894e237f11a2d7h,0ba71747ce5b198dch,05a701062e0d81982h,01b1d86fca13dc07dh,0857bebfd97c72e42h,0a15d0bb6d32eb661h,0bd7340177c320169h
 dq 01befa4c8c2d16470h,0d2cd69184865ad02h,0e882dd4c13c3c2b6h,0aad2800727805006h,0a7041d068c875536h,0f9ed672b4badc7ach,0c4ad345e803f060ch,01265122750ce431eh
 dq 06bc44f366720fe4eh,0469eef55dd4f1b41h,0655d62dac593e6eah,0eac2bab6e4e7b253h,0c47e418ea08c1eb7h,0e4bb759dd0df5174h,0df5b5ecea4ca93f8h,0b38949ec633ecd3dh
 dq 01b826b719cb2e56ch,042745839b8174a53h,067b503fcdaaa4f47h,08808a4f278cc02e2h,036fe9a04d1e21c1dh,0f594aa3405e5da51h,0abcc39d077362d64h,02d4cc8c560462308h
 dq 0ce71482200edb4f0h,0e7f8a3e80273e44fh,009f7a3b78cd31c5ah,01f0316f44f406089h,0c20d729a00ae54c4h,093e376bf55909182h,0198e8613cfe006c6h,02cef1b69ae4fdb83h
 dq 09cce97a40fe727bch,0f5cc4ed8b9585855h,02e6a69b12823e110h,0a02c23f2124bece0h,0c732b2cf2a4cf851h,0e7e6ffba59d79648h,0090606f205f7e61eh,0700e92f018b6a690h
 dq 01b6c49986a58abbeh,0687bec1eed8df930h,0718014a7e62a1ebdh,0a1da07f304017147h,0e41b102218397fd9h,0949ad502a8b78d34h,09abae478a30e71bch,0a2f4b7e359242a0fh
 dq 0e604b6aa1c589913h,00ac3d109d9564a71h,07e4f32d764cba456h,0e340891834a5153fh,05e7f9936a1efec2fh,0a360e90353a33389h,0d7320d069f8ff5b5h,01a5f85ab25443584h
 dq 06a21d3c0dde547b8h,0a970e0fb9ef6357bh,08b84f878a922ad59h,0eb7d56366fd6431dh,0e0a5152cdfd59901h,08e585aa49a3c1b2ch,0041ff4f804a7c01dh,0116bbcce173362f0h
 dq 09d57fcef4ea38d7ah,0248521ac1dbafb11h,069caa71607eb0a92h,00f731685e7946d89h,00d1f0d2622fd6779h,07f765d8b2056c43ch,0b4d0a62b2e4080c2h,0ff56492c748aab38h
 dq 01692382ba519a220h,0bf8403032b767791h,08e908ddc21b6874ch,07a0cef091934aa4fh,01c6fd5f4ec81ceb0h,00a59446a1219a605h,06e2357be20d8a21bh,0422f9f7406cae165h
 dq 0581001c852b1e1d8h,051fcfaf92294532fh,055fa85134079ffdch,064ffd03822158d67h,04fb732bd5ecda992h,0678615c073e26197h,08d0a2aeda96fc55ch,0e35df7b377b6c218h
 dq 08523529437b2d4dfh,00533dd9ec2cb7b9ah,024c6e93ee2dad453h,076ae7d49ad61281fh,0c9b12b7d22fc7670h,0d2d5f42b3eca8c2eh,049e787158590ced9h,0eba366b590fd1bceh
 dq 0f717ccf40d5326cch,09a6ddada0659f243h,0ba63bd0c6c130983h,0b896a1b78cd8b8f2h,00668428984174100h,0a8cbdc6f2319b590h,083e37dbd528cade0h,01624e05e9df80e3fh
 dq 0ce25901ab67836f6h,0043e6587b6ddb739h,0fb65938efffb1971h,0ab5f221e905a47f1h,0bbd7670b1f75f62eh,085a18845d9bed7e8h,0a5de074ac3a6e9fah,00335cdebf159be22h
 dq 038469c99b297c551h,097521071e58d2407h,0cd1b3d5c5bd225d1h,085546492c3850545h,0092cc87a8f43f1e4h,0cbfd86bd12b26c35h,04bae7d713d697cedh,06788c62cd11c6108h
 dq 01442e2bf354f8cf1h,01312042a4caa9866h,0c33d83db5c3ac700h,0e8e274df7bbfa751h,09a1b2b526db45062h,01b9aa209b67a1bd0h,00ac28b192b54cfc8h,0503b3e409613b27dh
 dq 08d7d7499978a6934h,043579bfbe05d1988h,04ad20a2bf9daaa7ah,0ece2cb48b4db40b5h,0b21f06b006f38f76h,0a2e7c22a5f78d19ch,07518d3cb7aaffaech,07492f1a8baaac5e4h
 dq 0ac3d1cb3cb9c1403h,08114e3eb06cc4db7h,093c3906d421b8260h,0902c200c42f35ddch,064fa3a14ceccacbch,0568cbba3e51b8afch,028e0d0eef21f4febh,00000000000119410h
 dq 04187a4f1c5410000h,0e6e5c65e18cc9087h,0f5ce632e04b581a3h,0c959def17dd45855h,07c09cb46673ae05ah,075d2034979ea704bh,038fa6b9c7770d038h,0439b5012155298b5h
 dq 0c3b0782a9854f1b6h,0ca5ba4f3bda22ad4h,0fe93753025310da3h,02c837e5a59fd4c44h,0aaee6c46fac5c19bh,050f70b4473fcb373h,0770a8da3255de92ch,0b54dadaf1c55311eh
 dq 016c24cd834ade9e9h,02e002d30ec118199h,05b384e1be0b1864bh,03bade89bbc8980e2h,0030bfd075005110dh,0318f51a7eb893fafh,0710b7e4625f6da1ch,089bc5828e123908ah
 dq 0103bfad34d024297h,05a3f3086e7695804h,02891d03b57b864c9h,0ccb5950ce597d83fh,00b14384621f05991h,05fbd8983680ac3b1h,0879b19ef45e67eb0h,0ece27427a184ae1bh
 dq 0d1ffbd878de3b0afh,0a2f57b12867f92f6h,0bfe3384b09f604dch,0e03d7f5f048fafd8h,00262aba7ab32b037h,069cb9543386a7421h,0e6e58607a3237556h,0c48b5f7fcf08f942h
 dq 09b00822e9ea6a987h,0821c57c6550a55b7h,049625764c2c50206h,06cbf8f1baf53a405h,0c341340959b86c4ch,023d298b590fd44b2h,009ae42ae775af7d6h,06b257501a9ddcf1ch
 dq 0c7ba1154e18f8f49h,049d8fd86b81b50abh,0273a71f6889a3b0fh,0155c6b64ac03cc26h,01e07739ec1ac06a4h,053952359f4a8cb21h,08f5ed743cdfa901eh,038d519a385c5203ah
 dq 0d3c7e3fcffd1f0edh,07b8f3f7869f646b3h,063c44eece679f716h,0db684f34ca5a45ach,0d638205ebbe33efbh,019557de098e195eah,08e596398da2f17ceh,057048dab9316dcb9h
 dq 05ae2993ce61868d7h,06a5110e27169e473h,04c7352826f120028h,0715653107ca54600h,0cf0bf196fdcb4a0ch,05f332ba72fd491d1h,036a641419d978eceh,0c21c85cea50d7486h
 dq 05dd0163afd37360eh,09011e5e5311bed77h,0e536de810ff6aab2h,04b6bdeca3323d64ah,07489ab8ee18b02ffh,04ddec85ce3c59203h,04432e567f8616427h,081e7398699177a77h
 dq 0d115c4ef41d33336h,0621a8e19c21b7cceh,024911f4724210f5eh,0e9853d5008fb0921h,0157d6f7c06a49e7bh,0770624f1ab2395aeh,0cad2d5605bfaf1f2h,0157138a138e5153ah
 dq 03672b24677e83d8ah,03889407055e218c9h,09688492b7775df5fh,0b983554050fba6a5h,07682cc25f2098b63h,052f7ca43a8508db8h,0ac3ce1ac76efb5adh,0d3368a90827e7426h
 dq 0db32092c78d077b8h,06d6b058d662cf48ah,008d53806a6de1f70h,06f8a88fc3c9c581ch,0e4138522644afad9h,07d5a32ed09746b71h,080865995d72b556ah,03dddcca2a6e33850h
 dq 035245ca8e375e580h,0198fcddc2baca15ch,0ba3c726794178aceh,0fd4423865e46acaah,0f57b62df5620f387h,07be0a4a20143e466h,0fe4fc1c8470c9159h,09bcdc3b5f998fc48h
 dq 0a3bfc85a66812729h,0fd4afb32bb29e5c0h,0e51a12c9be1ed20bh,04586ab3904ce6af8h,012952136ef9c50a3h,033677d33dea42b5ch,0ee91e72c240808eeh,0ca8d46dec670b0bah
 dq 0b5b72acd276be864h,029f065b84b724268h,0781dce04eed2a611h,0d0b215d1038c2eb8h,0242109f5fc9d094ch,0c739a0d6463fac41h,0397e750c098f2e4fh,070c8615c2854ccach
 dq 0fa8c5cc6eecef13bh,01105c90acae2f364h,0c2a7d46db2d691c3h,01d4fe035609e30d5h,0e794cba7b6243e99h,0a88ee061754bbc9eh,0c01535642224209fh,02947732fca4fc28dh
 dq 09c480029b90ceaf0h,0c2023fb1286236c0h,0f6e3fa4465512f1dh,09a84de5b8722f9a2h,06f6f7e77b6219529h,09a2573bc0d773792h,0c654f66593a77296h,0fef54540d1b2f96eh
 dq 013f03aabeeec3010h,0d3200d051acd3aach,0cb4e416491f75399h,0e5d6725c83dcbcbbh,064bf68ec7bbe0afdh,0699f38c12e4c4bd1h,0ccf7c39133c1440ah,0a8a82a7a1e77a8deh
 dq 0b48cab5cd5621d9eh,07ca378095902a9ffh,017668e794c56bc80h,0c98775f59aff41b9h,0e8f73401e7750539h,00678c17e841a650ah,049e0a9df04d06f09h,09d69972507c62d1ah
 dq 0b49e0bc87ce9f91fh,0f90df8f38cc8809bh,024205bad16409fafh,0256a2e5cd1ef0ad6h,03140cbd23080484dh,0e9c5f4d867d0b038h,08b3d81f784a50d8ch,0484c42fc9b3af352h
 dq 0ac0618f3086fe6bah,0fdc1567e50fcbe29h,02c34a4b491355f44h,0821958e7495eaff6h,0481ce9fd0425fbdfh,06a4c4d7f945a16e0h,072513cb4014d58cbh,070ed6ed4c09356fdh
 dq 0c8746129939f949ch,08b77f46fcff04557h,07d79bc963e2890efh,040be1ba91e56961dh,06125698b11192398h,08dc8dea2a125eb5ch,05e37a678dae38c63h,0239104ec2d50bd1ch
 dq 08f9af65d433ceba8h,02d067ab45a984ed8h,021e4264b099e1dedh,0a55fe07598ff9479h,086363e0756b1b220h,08d44c76332e3194eh,059fe3d3ada6a2baah,0560529fef5eefd43h
 dq 0c904cd8804ff1976h,07f366315cc48350bh,0960a8b11d054dd22h,0cc59911df7db8e4fh,00c28c187c9c52b7eh,01c2b0521fa8045dbh,0abc8e7adb72898beh,037385bcfd4fb212ch
 dq 0ba8ec362b3278a5dh,053294c98c9f6a463h,0cc1783bdd01778b6h,077fca9ddc899de4eh,045ad5c27ceaa746dh,06825ae2f1d9399feh,0a67ff19b586b1695h,0b5973ec62e3ac939h
 dq 0e030ca9487fafefch,0b6338900cfca2f8eh,07f3074183c78f30fh,02cb277f40abd976ah,057dff01ca77132fch,088c10cd27c8824c9h,0ba9c34f7386ed027h,080be35c8ef9177f8h
 dq 055221b0652b82216h,02b7f99066faf98f3h,059585dbb1ccd0f0ah,0633da47838661f8dh,0b2dfa4ca7ebbfd8ch,09c16967dfc706d61h,0617e58e903f1c8fbh,0182fe5fae544a773h
 dq 03440213d93108bdbh,03ced97d0594360beh,0b95f00523323e588h,04b1de227f682ea07h,060a1273af2371581h,0669a3e3138e583a7h,09bf8b877c6461661h,0a1421a0229e46a4ah
 dq 0dfb9ed0f90f87739h,026fa879ba6826e36h,02ce9d77467381887h,0f277ca71f2e468fch,00a426d6e18fe416eh,07989077f3fe9c8beh,089f54d0af1a0ab75h,0bb6393131a55feaah
 dq 0efaa4b5190da9187h,0d6d02066e6fac86ch,0b50c0ff5ff02bed7h,0b6e9e40e235db039h,060553b86e3f0c39bh,07f770cf71364bc79h,098f01651a87a3f2dh,02a62c60ebf512577h
 dq 0c83292e540e78e6dh,0e0f992ea1daad449h,07de4268fbf614357h,0f38c60ca0842087dh,0e170fa0bfca68bbfh,0561e1c0a295733b8h,02a28540115bf3f97h,0904e7de66342c39bh
 dq 0a7aa65ecefbae419h,04f8e18f0632dde1ch,09e9e60f3d7642d93h,0116c4c8d581ec189h,09193e751e812b2d8h,048989d24eae900c8h,0602ee706ef1d6f97h,07b7c3605862680d6h
 dq 001c5f9e60812dd29h,0eb504e350fc4e9aeh,091f62fa3b50c9851h,011f9e18c1ab2670dh,07ea504bb8d3a0729h,09c59a61c5f2e8fd8h,02e92ab244196bfadh,0dfdb667aca4e56aeh
 dq 02d91726de113091ah,01f72d692028f53eeh,0559fe680b5be3334h,0c32d1ca30b210a65h,0af1739b34e0005c6h,02d73ff161ee8f1b7h,0af0909b930717a0eh,081d54e436542b6c5h
 dq 00854b99763cf319eh,06f5929551e1d9328h,02ca5ca212054bad8h,0e1bfed4ae03a46c5h,08ec098c8392651a6h,0bae6d1384ccb0d83h,0cc004866130b8a38h,000000000804b7a18h
 dq 080bde1645a130000h,0e3fd33f4770a1515h,040dac75d5e931991h,0b8feb32e7ff5d92fh,0a622407a11b4908eh,016a61447549b2863h,059f68c04f0c75a72h,0992eed2b54735b4bh
 dq 0694ce8553a8f9ce1h,07646e8fc8bcc7781h,0cb0727d227f1c5f2h,05408bc8bcd3604a7h,0cc39194650aefe3bh,00a5166bce492c223h,047c0bb527d65d891h,00540cafee0eaeca9h
 dq 0f937775c9277c4a2h,0bf402db401ab6e92h,0cc892d783754b989h,0ff51b17f2037745dh,07e8fc2c45247851ah,0eefee0af119b389fh,01e22b88811a0ba63h,0581b7d62db53d345h
 dq 026785fd6315e810bh,061f7f39122622c29h,0b1e2f006868287efh,053bc2618626f6f4ah,0482f8664309fa753h,0dc8425ba30582e77h,03e7a52926a8905c1h,0a1ab1f112096deb5h
 dq 010a4ebe4b5938a4eh,036f806b91d5f6ef1h,0cbfe1cb1dac39d2fh,0087a15804b5dec60h,082b57915d0825341h,0c803caf6d012348ch,04c811e5990766293h,0b09c1c1604537da6h
 dq 00eba10276c92ccdah,0998b52c4a525a730h,0d0871bcb2bfa88b9h,07e08c290e7f9396ah,0df23286413d64286h,047386fb6794066abh,0f8aad7f8d8ce25c0h,0c6d2aea552f8cd09h
 dq 079430f9d063c9267h,0bb9bd46220208ba4h,05b26d203b3e6f247h,024d9e2e12e1b4c0fh,0b63213901916f640h,00a74a7c0f72d20beh,04483983c23d266e3h,070b7f696cdfa307ah
 dq 0ad356e9a976034efh,07989d3e8c8a098fch,03f10641877747b10h,0a2e083a12833584bh,0b748362dfcdbe13ch,047c2ba456a9be1e9h,0c9734ebbc7b3c912h,0abbf1caa2fe1548ch
 dq 09d36c4b2b9ab7a1ah,065eaecd272614a3eh,02bd1197a3db95fa0h,0f1dd287d45f309edh,0ea32124d27055ed8h,04031531f5bbddc40h,0094fe21b1fcee0ebh,05ff8051066f281e4h
 dq 0ee3b2f20d378922ch,06d893fdc52eba01bh,0eead80dca9d2a691h,0888dfd872d1164bbh,0a64bb5c1192ed35dh,08e6645c072d2a158h,03cd40f6c93cb13d2h,01778d530fe9d519bh
 dq 07a55280cecac7c64h,09fba6a7768ac17d3h,0ed3614c869f77b11h,028860e9f975d3e1bh,0bb99f7635a76129bh,04e3fc817f2f47355h,0f390130931a4ef4ah,0a8e9894b5b645575h
 dq 0fe361cef4c4d07f1h,0bebe0980fd8fe455h,0422fc55fe194a52bh,0a53397c801f369b0h,0631ec0bc985ed0bfh,0bd09c52d3bf1b1fdh,064c64edd2792de8ah,028ef407bd17ba2ffh
 dq 0dcb35d1d3c7abd74h,06347e540331ad8cbh,0061a2d8e4e4e8240h,0b20a5fb7fc63c819h,0dad2550f0ffad6f6h,0c8e4db187d1378a1h,03146859a498762e0h,06df71243d471749eh
 dq 0f7f08c221286813eh,009a044b1a2ec6762h,059cf4b025c081a5ah,075b841918855a3f9h,0e5248d63570e0747h,0ab9210a3c9906582h,00894f071e78fc353h,0346d558c10b9a02ch
 dq 039e868dcb12117a1h,0127acae7bb244337h,05f1be68c0dcddc7dh,053f1c820a4defe2ch,02446ea4e0fb8b14eh,03e5814c8b0c75b80h,0f7b71df4a023baf5h,062c94be18a920cc5h
 dq 09aa2c2b85f1efadah,074445b3d598cef4dh,029bc497785875415h,0447f68f301ac8404h,04a61a6a33b2f3ad1h,0009997777b621e7ah,0969d2e024cdc6a78h,006b7d01238f030f9h
 dq 09bdd318375bd0c75h,0af48a63b7374e1f7h,0520ecb913ef88701h,0cb76a8cc3c321310h,04c80306dfa27d0d5h,0beb3c204d9b30bddh,0635c8d04d09f6a52h,0415996dd16f4efa3h
 dq 06a821fba7b545fbch,0f8d5b52ebc7d4479h,0bd03edbb6c913659h,024136377a2139f04h,0d342dd325c89bd0dh,04de4d43d6040b776h,034b96f5ab6d5a699h,00eb92d3d9db1723bh
 dq 0225419ad7723d905h,0938edec17b63228ah,01eda56fe979bb364h,016e4a22a587059f6h,0bcee22b62f55873eh,07ff2e1131499b928h,0465d2dd1b3643a15h,04cead00c9443b666h
 dq 0dc7d43bcd1a130d4h,0fb264f78a1385f7fh,0834e2f0bc951214bh,0df89ee04a7a0c85bh,092d447a9fb2a2c9bh,0f67fe8edc9b10f13h,0883a651978a77eb3h,09cdacd8d4ec7a896h
 dq 092f0817a038b78d7h,09265ef749b56247ah,02b3ad6ed69a1a84bh,04fb26a48956db37dh,01bf9629de37c7f98h,0d0752fbf0a856726h,0ba0e31d53cdd936ch,0cc06e0d0dc517c0dh
 dq 033297780fe8d66d3h,065921dd200d6565ch,0603c774eca5fd6cfh,0b2bb69c305fdc09ah,052c1aa8702f7777ah,097275c08f069d918h,0597ff167e365d683h,03bb56755fd412b28h
 dq 0be48a50ec16ea7c3h,0b886a250037d1976h,02d87ed862e3e93d6h,024f6ffd35a832178h,089b0f2d8b10729c3h,029e870e68609f6dfh,0e34e60f5a2d8c770h,0272cbe74adc58601h
 dq 0fb10b97c83fef456h,00abdd251f9f8c2ach,00e2c703f07dd60bch,0abfa3c6df453bc77h,0ff23b579a2692ae5h,019221aaef09b76bfh,05cabb77f05af9ff4h,0cce9c8c8d91330a1h
 dq 0206116ff5ec32bc7h,0515b851f7941455fh,04294a835f6cae7aeh,00150590960357968h,0b8449c263080cc3eh,08982a887387f04edh,0e0994e47adb4c893h,0bbf809e68091221ah
 dq 0b07ec1af69bbb527h,09038cbe18cc0d25dh,0c8722ebab30b2746h,06186a083f7e17f4ah,06cab3f9d9a281836h,047183bf2dd3bb9bdh,0a6b3d5088823432dh,0fba80eeb12dac181h
 dq 0bb1252504de2bd56h,0c5795ba6cfd9c0cah,041b70e20a30ae0d7h,08063c16059a2a5e2h,0e84ad4d8855d06a7h,0e12866ee34966a25h,0aeaa9d0a0b5fa955h,07d7d81445f828e9eh
 dq 0e7c611a90061571dh,0a496763c88476b4bh,0d104993cf5a30097h,04532284bfc50c01dh,02f8f6c901ed67416h,0846322ba86d8763ch,019cab6265396496bh,00c6250760aa7f182h
 dq 08892216050201011h,09fb16abf44c991e2h,0607af73c3481b463h,0067c4c21142685beh,0fba0d650a0271dd4h,07dd559354f65667eh,069edefc459b384f6h,0bbcf50dff0ab260bh
 dq 092a88572fc3b2f4ch,0ec5f351ab38c3dc5h,0ec6f8680d22db784h,0eb43be855b12c6b2h,01e6b77ef9eb44156h,00ec5a854ecd682ech,0d77fe1da5789ed16h,02553d9fe9edf7de4h
 dq 0dbe5274cb5748221h,0edbf6501474d0caah,0a0e1ec985cc170b5h,0aaf4d32174c0639eh,030ef6c9c6e3693cch,0d41be16f4949874fh,064a0ce247d93577bh,0114fa8347836efb6h
 dq 00a1a64ebfd03eee4h,0b1be41e250951d49h,07d5052f3b095d2a2h,099d06fe4f0ced632h,0a28c67db3bfcbf3fh,01415a482dad91e98h,008c942f23e05d081h,0bc494189ba33fda8h
 dq 0dc14d4c685e456c2h,0a5977e679df4739dh,0def5a39393bb10a1h,0906c07cf637db1f2h,053a89712b864b812h,0c636c6d7a505d5a8h,09fd08ca0312f0177h,0e116b55e1322e8cbh
 dq 0c73fc9f5eba1ad71h,09ae88772d7413ba6h,05bd3a56d8213b3f9h,05d520ed595301fb9h,08aac316c546fcf8ah,0b1523f63bfbcc00dh,01971d349f6a997a8h,0bf8e2dbe01f106b2h
 dq 01d90ab34df043a52h,058e6f6196aea17d5h,0a1a9b5122eda36feh,05b05097ba4d06c86h,0d9c87ac181c3d3e3h,04d914902e535401dh,0cae0ee6fca6af784h,0667674c188826851h
 dq 071cf2f2fa0ea8f35h,05eff8571c2089ccfh,0000000000000008bh,01cb72ad3e549e000h,094fef24fc563303ah,043751ca769faa3f8h,08c13a094ba82d34dh,06d1ec8751ca522f5h
 dq 063205e0038b51fcdh,0575a530c550cc3c1h,0c5fc5b58dc58fdcfh,01b9593470408657fh,0a58aaeeb614efa37h,0a3667f3d15a198f6h,0f2ce28dd1307752bh,01fa42208990c7cb5h
 dq 0c8bd93d5bcb99798h,0f25f9d39df089ca4h,004d2ec07d48e49e4h,0c9063ed717883c0bh,0590b68c75c8e6919h,0bd4b7c60e5c9570ch,0a9c57eb5fd849fa4h,0dab19380abef150ch
 dq 0fce890a1a63e46c7h,03cf22aaf341b2266h,0bf5dfd17715c6393h,04874b5aa31f13fb7h,01c84928c1b391980h,0bc4507f4054cc333h,08ab79d80a36d6690h,08209a3950327e006h
 dq 0e07bba25432d509ch,04ed448047721f256h,08b5ec10e06e42568h,0ff6d24f0a0d85a5bh,0c3ef6619c32901dah,0a9d6eaa6324cf8dbh,061af1bed32da9f0bh,0d8179885d67fcc89h
 dq 03a7f945086297823h,0a5f0d627258d1454h,0a4440e5e193293ddh,0998325d1c94fa574h,0c5282d5cebf36b2ah,0474a2f3434139bc8h,0b018c2542c058b08h,0cd73fed3e79efeech
 dq 0f52c2a9e2a881a09h,0b7f406a3f563edcch,0dff65117a17b83eeh,0540f7f5e22a99706h,01768664aafd01c92h,09aed66fb705f2ccdh,0687330c70e694fbbh,057f751d686ade0d8h
 dq 053b3f42665aa1482h,0843bc2c4cbe82ff1h,086de3d7e54b5977bh,05383269a98fe886eh,04c8ebdf1da0c647ah,0e2edaa48507fa954h,0d05c9236a7fa8ff1h,09d7f3bd356b05f61h
 dq 063f4ee5f8b52de17h,032185d000232aa0dh,02094ec5ba742a485h,0e0a0b3e9e2ee10d5h,03adf0c660e625030h,01ccc02f5e3095d61h,0a97eefd0289b41cbh,03c7ecedf46a91488h
 dq 09f04531c90780fd8h,0bba8c5789550a77bh,0b0a86aa6e9d50925h,030daa50c2670e3b7h,0ce5ee5c3fe3243e9h,044c5d47c0011d000h,0587bf7ab542ea291h,0c647f0ecfc13d9d2h
 dq 0aec35d7454393c30h,085e46426e69492abh,0256cf928ed2aaf5fh,0aa6983079a3d4b52h,0087a8da77cefa478h,0de26c63de6083d03h,0845680ff22ea3db6h,01a0e3bb82b9b541eh
 dq 0c243f6e105563b31h,06c9af176cad1911eh,064d14b65e55e103dh,0bb3dc816781df1fbh,09ee4364ad72a964eh,0e1c26faa276001afh,0b5e28bdba823d271h,015781558b2ff665ah
 dq 05e748a3682477982h,0320027b14aee85a9h,00b5949590f009bfbh,0b071b0270b28ca11h,0c3502ad92e85b577h,02c2cd275525bf1b2h,0e1e7c08a458c1660h,0b9146753a31adb3ch
 dq 007de27ac5922db47h,0208176ba3b3431ffh,0719bea9f1d61c594h,05614f25da409cd45h,0b9103fa004d9d131h,070d273ec50eaddeah,0b2c529c6d27a661bh,0bbeaba02038be91bh
 dq 03184951dac2a93e5h,038aee84aac61c751h,00d5dc2dc8ce71492h,02f664b170c3448e2h,0b6d09f095fc1756dh,03b72bf49630f22b2h,0f8972d90b4adc879h,035d00f17d70b33c4h
 dq 0528c6981ff0ec5dfh,0645eaa47efc364edh,0ebb92489efc6acach,0b7fc26965f0b2fdfh,0613961ea4b2ad3bah,0a9f543d0d3120be9h,06a7866e4ade932dah,08667c950e644a5a4h
 dq 07784bad2ed36f020h,0fd7f883c981a8aa2h,027cf5a18fd51fe4fh,0334eab70320d8766h,06b796e589baea748h,08d5b8094ded1f52ah,01c5e1b01d1191368h,028ff70b4a6941b2bh
 dq 029b0449cd45c1e6fh,0ff5c151098bf5ca2h,03d16892ebe572b4ah,0b6b127f2bc275444h,0e6e7b7a8a7b6a34ch,090eb4d2bfa91a65fh,053c571f235ef52d1h,0a1831c16475572e8h
 dq 0dc622ae50ee40b21h,0f122bf28912d01d1h,0bf8e29f2bb6c53e4h,0da5a59f2c26738c3h,0475b72c717b0503eh,02fa82e08582d3178h,02464083552be9f00h,0351413793a00c63fh
 dq 050ad98c555fc7183h,0c514fbcc708c5783h,0f11cf77aae35cff5h,0caa306a38367be29h,0b84b72c5f042b567h,02ed5baab0fdaee8bh,081f70f23c873e395h,0e767efacf3f78b1ch
 dq 03a1c23ac20f4f07eh,0570b65cdcbafd801h,09c8fd53637a4b116h,00408f98d8b8ae0eeh,0544a9daffae7aee3h,01e147080596c5acdh,072a36e308aede85ch,06b060616d8388116h
 dq 0801a81a55d3ed754h,0577ad59e7748b76ch,01877c39af65f531ch,07ee88e52891b08c9h,09e7bf1a0d2c5795ch,087497aabc2b204bbh,0c520c9ee0ef72db0h,03208732e94b4596dh
 dq 0958b5aec083f7a80h,0b176849ed0c5f08eh,03050c589f256c033h,0d16be42fd16b6451h,0e853a82e9fc0c0c9h,005c335d497f3d448h,064f5984b2f77ede9h,0572794f860ffcb2ch
 dq 0d14cd4a6bebed3f0h,0b0170567e065f384h,0e2d19370c56a5207h,05dcfe14ad88e9953h,0e4f2ba346d258d41h,07a7f8ae8e5cf2a48h,0c9c294ff03b0bb94h,0eb668768d7595523h
 dq 04eaa2c4f252fa082h,0954e89997b53bd61h,00986101c47ac2534h,04a4dd134258c2377h,00f77757d47f31f31h,01c011e82b68a69ach,0854897fc9d692602h,0ff520639fbf7b4f8h
 dq 0ad3c702832a411c9h,09502019551f7fc04h,04f664a8b5e9dc77eh,0bb5b39dbf500c0dch,0d8ae4eb12d81ff8eh,025570c84ea832cd5h,055a8519762dd28a0h,0e0466a706e5d9980h
 dq 0dfb18ad9848e002ch,0316e185ade43d1ffh,0aaba3bcc4ae5fae9h,02f4ffdfa60334dbdh,0493d1f77f068e503h,01482e4703dfa53cch,0c55e85e0a42763deh,0cc1c16b0acf4d084h
 dq 0e0e0bd03b2360155h,041830c71ba6ec225h,02ec70f1a3a5bbd34h,09110e68f22e5df17h,0d0781bf556b5a107h,0b89d282be4c884e8h,0efa6a4a5ca6c093fh,0100e2e62c3f59adeh
 dq 0235a8ee093090962h,001261fd89ee1f9c7h,0a05dd6bad8ef6623h,08a0379e46ea82013h,0aeafb91c19b58cf1h,0c9287232fba3279ch,0fa774c6656c2adedh,0ab656c80a48a4cdch
 dq 0db672db920a70a9ch,0bfd82c3eaec54f9ah,02690de9ae5e83d29h,061667fd3f9b9aeeeh,06037781093e841f9h,046a615dd2a3ab402h,0936f02cf8ee4ae41h,0aa7c6ed1d45faddbh
 dq 0f753035adacc4f29h,03e952fa0760911c2h,0b9df8513f3078845h,0c8359b0dd1275ee6h,0fa302f9c1de7ee07h,029169b99e87fd233h,0b33ef2e90060783ch,08ba2022be3a83c0ah
 dq 026d7b5717d941ae1h,0792c0dcf98509877h,0ea66edab910c37b7h,006f219331be4fb06h,00996b7c599f34e52h,0951927864bed5238h,003a927db3732f9dbh,0cc77ce598950c6cfh
 dq 01b50cab46f77e71ch,0aeb271dd67e9c219h,00dad961c9b1e7489h,09e029e3a0f043591h,0b8a328be3cbc0adbh,0edd9f67695682df0h,05247f27b39286203h,0201e3fa4f1741f10h
 dq 0a9aeb8c2b9a94924h,04b28e076b87cb25ah,0a14f47813b558647h,00db5cf7825b0ddd8h,0565fb412825dc715h,074522263c1090e12h,0d3d4ab822921c49ch,0b364b10977bb3ab8h
 dq 05d6dce7decc1be96h,0a96c07104318a81fh,02b38b6617d6589c6h,024d7fa451701c757h,0ad7777b17df90853h,0720394d17e97bc81h,024247a4922ba2bcdh,058360196d63ab4d7h
 dq 09aca205e61946f41h,0b407dd66385b9d40h,031bfb30a016a7e21h,040a61b16d72c98aeh,010cf578431589a63h,04eaef57efdbafc6ah,00f00000000000000h,0d137b940481b1cc0h
 dq 0e6a9a8f2a0e4e6d5h,033bab3dcc3bec00fh,04ce6f86cc822e77eh,0a220f18c92a8ba5ah,016018c8b5b54a7deh,031ed09bd521939aeh,0252cced41934bc37h,0a6c014f246ec5031h
 dq 0a53a2818be4d4e67h,0d3085328188b49e0h,084db4c04d95462d2h,0f2351c4829705aa9h,09c8d0683092e0722h,0e8aa3268fcfc7f25h,03bd6a3ed428aed67h,0987ed4bb5abfe52ch
 dq 0bd42b380438a2739h,0529954c58e978aaah,0e657f734112034e6h,049374434ac5a30cah,03038886ac6a82e24h,088d6a1a921dcd05dh,0f250644e52c3a04dh,04e77cebf560f6ef1h
 dq 08e574663dec7e54bh,0c7358e4343e72407h,006541034a7945cf5h,06fbf6469e47e667bh,0f5364eed59e2e6bch,0bca745156dc1bda9h,0cf9498be1dc90533h,08a9b5683e7d5998bh
 dq 01113c114c8e8385ah,0e936ae659aeaa653h,02e1ba3aaccd7c8e0h,0fa0ac5cd8f045d24h,02c355ed65e9b2deah,09341653257d89ff8h,0673bd48bd7acd758h,0eed52673ddc0e456h
 dq 040d024c1aca07b88h,07e27ab791414ba30h,07ff1d272836fcea5h,0927afa487ba51c57h,0adef36ebb3dd16f0h,0c9ca62de4c0b76a7h,01ec615c6f616f453h,071b3a66d96c4845eh
 dq 03bdb1e5fa8b572b5h,0f78b8d7138f82115h,085682e54b3740963h,036ce507b81619450h,06ddd8d6bf9c02812h,03da34952a3546fefh,0d0afaada7628935ah,0b63b5389f41f6143h
 dq 0cab40b4a7cc2cf6dh,036aad044ea34eba7h,068da51ee23462d10h,07097433cd99f0f68h,0c2ab1a1489360cf8h,09bc8c85322a49096h,02f2302ee667edfdfh,0cf1d47fd57e7c2bch
 dq 052a5dc5280a9ac41h,0607cc2a85471add3h,02ffc193e32e68337h,0329218c9978050a7h,00f5723a2675e3a6ch,0a34098da1175bfb4h,0835cae672ef0321bh,0904ded7337cb3c54h
 dq 09b312f72009b36d8h,055a5d17c5d147c9ch,03c9604c5dd9f8bc0h,045dfecedfb3bf9c7h,09fd5eec28e638323h,02daf01b3f00bd5c6h,03ef469098f3f9d67h,0b9de117c043bb8a4h
 dq 000e087c2fbac4e16h,0e690a1fa0a0ac054h,0e87fe568e5c804adh,0c5785f3d562b3efbh,0c50965a843505511h,0ffb0fa84693dca14h,02d14ed18dfde78ebh,0ac8f68312442935eh
 dq 0f5570b900d7e9484h,04e3b63db89f22804h,04b8d09856f0d8c17h,083a7044b4e9bf525h,0ecc97d7436e56ea6h,00ad769577f5e71e6h,0efc530aa1dd809e0h,03fe1aed03d5757dfh
 dq 0aba71a5e2f77ab9dh,0a455d1b81dbea297h,0896f866fb592db0dh,0ee0e42c3e8b45e5ch,0d804939d6c183a03h,0c977da74b0858dafh,04b539d826e30a748h,06c28c14778d6e880h
 dq 0e74508e733fe3601h,0fd0d608640bd7a0fh,0259b2cb330aee8dah,0b16328b3442aa989h,0bae0c73c074d71dfh,08b59743729a996a6h,0f8fcb449dc7098d2h,0bf147902a9eb180ah
 dq 008a44772d4916e3bh,08ab2cdeaaee46d9fh,01b0479aeea411fc3h,031dc88a211c08db4h,0bd8a37952ae08dd4h,0a49884302250eef2h,014d503d4850c3e20h,0a98aa4a0a56c2909h
 dq 09f10a399f233ae90h,03e1bc4e48992ff5bh,0287360c1046625bbh,0c16f61644af738ceh,0813284fc7e703000h,029c5a75a719c1a2bh,02b93e38a950079f0h,07dba264282a43a1ch
 dq 080845e8558e8a8d8h,023479069b0fa9a60h,0fbfc5823ba5769e5h,0d968f8832d563e7ch,0fc1cbccf93eeee61h,03c686683bf632bdbh,091376f145539acd4h,02f5e4184bfa26ba8h
 dq 088dc31302a8f12ffh,094745c544aaedc62h,09b26e23a88279ea8h,00e27bc0da01c8cf2h,0ca12752768eed9dfh,0838e259629ba3611h,0c939c674eba4b887h,0eb001a3f790c710ah
 dq 017d39004a7ab80f3h,0762ea6c738346ffdh,0fc1b0d4100fa1776h,0f2db5dec18cf7983h,0211efd4358ddc68ah,01842a48d9a22cedfh,0035a78aa81dd28aeh,0cd103f62c31aef6bh
 dq 072e44a71f051c7bfh,0173757f810f444adh,00b8eb7ff22fa898dh,03908ae13f1cde230h,05cab6892115a8dddh,0e52859b4b7d839d1h,0287aafea7f6962c1h,0230921aa5dd997f6h
 dq 0b10d915c4238cb57h,07346417c3ee57ecbh,0a83fd2cabe5922fch,0be32d37bc36939f4h,0b379c92236b9d9b1h,062d043d9d4ac1847h,07b997c8ae5807509h,0e391f08944848cadh
 dq 0c848c4d426b3dab2h,02755255d11a09539h,03197f812c6187df0h,06e7abdaadc5f6bbbh,073868a1d48e42077h,0d14dabb8fdf3cbech,0f27ee280f7873510h,03043ec677d6767e6h
 dq 0b2a64dd656904d89h,0a6bb17a21452802ah,0c167fb5dc60f815ah,0d41ee0c9133c0b03h,0e70b7a34058917e3h,0a27c54dd0814f026h,023b47dd996ddc36eh,04769f73bcef1a81dh
 dq 09a87bda18919d31ch,0ed05565f7a5ef6f8h,0d71b30e0ac07a3bfh,00dc9c49608f33d81h,0c3824443f02e4555h,01eb408e96f49285eh,033b96353c2a45e16h,09ee05b983d366ff5h
 dq 0d89ab615b931748bh,0a7d825a11e07008fh,0f9d66284f6c83ec1h,017214e91fac449c0h,0c16c69e57780d436h,046f21295b7e026bbh,012760b1bdae89d4eh,00dbb322ca899e372h
 dq 05386806f6cb93ae5h,07245927b6644f722h,05ae97751e07ee77dh,073dfd23f28169c79h,038ebd206956e1e4ah,0c6b28bea0867948bh,0a48c9ba2303f9b88h,07ff593c73afc61b9h
 dq 0fa35074efec1ed95h,02db93380bd17b987h,075d0ad5daefa1450h,043a77b427ad9ad10h,0fc4ea214de7ee5dfh,0be0bf91eda008a5ah,04053083580dd0700h,0242903c22db21adbh
 dq 0c4d8a6eb6324afd3h,0afe04fa4f168da88h,0f2169c0ad30ccdebh,0216e4b1aa014fff4h,0dfc487ab29729c9dh,0fa3e29bb68974759h,06bfc91c7a13890d8h,0e76bff80f75ab8eeh
 dq 07b149b63091b3301h,0b317bd650b292cbah,0769ebb7c45235dbch,0dca0db89e85b64ceh,0ca991a67fa145009h,0fd9e03625fe49895h,015d54e6792058545h,0b4ef69d2f0dd5a1dh
 dq 001d7ceaccbd62c69h,09cd2151ae40a6171h,07a586d696045b204h,0f00d8458c67b41cfh,04f1e570e29704035h,0f36623de4d6c21b4h,0ae8c583b8f824c3ah,09139553bccfd0992h
 dq 0bbfeae6a5f89e84ch,0e04a988da16be1aah,046b71b8de171efe7h,0ba5578fb8c42697fh,0ebd4f4b963b68864h,021cd515332fa1637h,031a17bb9528e47bbh,0109b66e21c8bd398h
 dq 0c25732c4f4bcc03ch,0145324c392456895h,0fe7008417048c9fah,07db609ce9a2f9bcbh,0fc968ede911acee0h,021c0dbad52765a05h,01af239668648fd02h,0d3e783375eed73c4h
 dq 0419e67ef92baa629h,02c0bd4b7353cd24ch,075218a3501d87103h,0dbf8bc739c80f17ah,06b03e4143eb2b66bh,0c88d9a7d9873f904h,0c98c27945a10aa04h,0f68bdfe40129b49bh
 dq 00e981a0aa9186f70h,0e63cad7c4bd5537eh,0c9f2d08e97158f94h,0d10790a00534a3ebh,0e5847e6387fcd1dbh,0a3447fea166dcb31h,0100000000000006bh,0cd062b068b63b693h
 dq 0697effdfc0eabeb1h,0775bcccd4a325e6fh,0a55425b78a9772bfh,0b43b64494931e95bh,02f78cf6cc5bbd4c1h,0170e645fb35b23b1h,031bbe273f4e446aeh,055e051b5a7eaec6dh
 dq 0d6e4b6c5216bf7e8h,04f434640bc734777h,0f35728d25e6ca3bbh,03e4976743d760d0dh,0abc01e1187658eb0h,028abf9e6b6a77c31h,0708c8396245a9753h,0ca7c7d259b89643fh
 dq 049cd4b5818ce93b8h,0644271cd1105dcf7h,0f13c9ef2b4e06439h,006cfadf766210860h,03fdd9b3024c12180h,0b192ffe8e9df7be8h,0493760bf6eb6aee6h,03a9758264e9eb659h
 dq 0f513626f0db8ac81h,09945c78b618f7151h,03c192ecda1567e33h,0506961f3059a749ah,0c017a4596e09146dh,0cf1e7759dcfa9507h,0de38e9ca5d2cef3eh,02fdf14776609d202h
 dq 0031f51f92d192bedh,0331eafa5c2c057fch,0f6264bd41b59aa3ah,01213b1f05d2fb6fbh,001bb777632a36957h,0565ee74b2efe1892h,0ae3642360de86f8bh,0f5ef118a9ea48ee8h
 dq 077dc56caae10eb63h,0d04e8cfbea9e149eh,0c02fc75cd93b6daah,0095d0722b393c93ah,0e81e3b7fc874d353h,0c8e1d70592e91ca8h,0fe96247f03d901fbh,0a53d1ac2c50be96ch
 dq 0b684488c28cda111h,0ef41966ae286992ah,0b93073c6a09e7ce4h,03039d673c2d003d6h,0740c7f0624df3748h,0f734171b67fce493h,095dd8b7666b069e4h,04205a8454722c8e6h
 dq 011ee42ff84487459h,0b5bae44a0e4a9883h,0cbfc38ef2bbaf7c4h,00ff8c21131ab8ee6h,0acf0bbad8b431199h,0def8db155962777fh,0be78afa1189d87bdh,0fc5f6ec946a6efb3h
 dq 036352d196a4e64fdh,08585f15650789faah,03ffb361e7cc9faffh,07c87483ed4982081h,02a020c183ef99976h,0613862ab510fd3d3h,0fcce49f5918e4be0h,0e704b09acf1cfc14h
 dq 0d99a41f62d7b87ebh,02a1a27bb4dc99547h,09f0f3f8ec9953be3h,0c13285ed05bc5270h,03def4615e86594fah,02f86ad67326ae861h,08dae4d2b90881ec5h,0770b23311fef82e9h
 dq 07b4de90d29b08704h,09f2c55e3968a5fd3h,026df8cfe027abbc7h,00a9233e9e18e6e00h,032921bc0a3e53480h,0b2a0b2c86d4118a9h,0c79da34c3671c2d8h,0940b20c9a113f7c2h
 dq 0af2eaf504a7fd8adh,0aa2b87edfc2e0c34h,066338f695096d95dh,032cbe6b0f5a2ece9h,050bfc8078a31399bh,0cee31a783733eaf6h,0164a811719e0491ch,0b85cbcb4cca6d0e9h
 dq 042304c025017ff9ah,0ecd223f3a67586f0h,0a6df5c0c3cb6f4d8h,0f5b35621eb8aabdeh,02320741e3c96aa04h,00a2f48114801faa3h,005e4ba4f48861440h,0651ade95b50a6dc8h
 dq 0058a331154ff1188h,0b2d2ca04d1733f5eh,068827696f7adb26eh,03521c0929247ca5eh,092116f4ee6d60e01h,06b0b690d2187ed65h,0ad283e4bc6d7bdf1h,01cb82e0e72f9faech
 dq 09dcfd240f0ec6980h,09e7243e8e0713f98h,07fdc3eefe63a3c84h,0c9a445b891ff0519h,0825a5d4afe09388dh,0b2362da2af88fbf4h,0a0f4ecb44ccfc8c0h,06590ceab09ed7affh
 dq 085a4ed5412648486h,0e1214abbe099e247h,08a0db3dcef8b75f7h,0f696e9a132f88593h,0a67b7cae90ebe811h,030c8065d1bf5cd90h,09a65c46884ca6d0dh,08199bad8f142b724h
 dq 0bba1c043c8b9baeeh,01b5aebe77eca9e75h,01867321032b35cb9h,0131460f532ce0f8bh,012a8076d0d4e9392h,08df2d64ae70e3856h,02e398829b5880237h,01ad10fb390c93e6dh
 dq 0cc50c8cbd22c64d9h,09188679bbd8e73dfh,09aad3e7697a35c19h,08d45c0ca30d1db6bh,024492f08be68344eh,031b3fa3b20d9b7fbh,030d9d74402150b59h,088ac01193a198197h
 dq 0ca515d194ddf8416h,005c3edca070a20d1h,08e3aa2da87c7e0dch,0c573c96dffe1408bh,0c368e79bda4e5cbch,051456b25a39a5d2ah,05674cfa7af140674h,03d919350d3d0b43ah
 dq 05397153497d12c2dh,006280160f2a11eb2h,08c5b20797946fbadh,0d38c91e5a14c437ah,0fc6480fae1e2a45eh,033242871ff360153h,0f9dc9249b626af57h,0fe78ea906832f772h
 dq 0f7d531080610fb84h,05b016de8337c9329h,0bfc9b0748d5f721ch,0d0ad2e732100b688h,0434acbddc95bce6dh,06d0d13c34529fd95h,075dbe1617d7358a9h,059825cc4c2523819h
 dq 073c965daaafd7dbch,02447824700a24c57h,0df4f689ec50e43beh,0f999451164af489fh,0598358c0a96e0abch,0ed34c565b69daed6h,0ac8eb105b6ce87bch,0f67e7cdc34bf2afbh
 dq 055b3c8d6998c6252h,054ca18c05a1cf234h,0d1007abd399575aeh,02b6cdca40437b630h,0a2e9a1bdcb68f491h,0c556fb20e0fbdd62h,07df0ea9b3d2674bbh,050f48175da245a3fh
 dq 0a9da5cb75d307d92h,0a060fed64345186ch,04cb03cea7a22fc69h,0a76a84f8075df60dh,0687362c25212403bh,058ca1dee2b644cc9h,0a3cca6cc13603443h,0bb9b58b7e5f245a0h
 dq 0c14a180df7fb6535h,0dd4b2722c216eb56h,0fb3774d3ae1386ebh,0a806f02dc080a939h,0f9c747e9c9aa5c4ah,02d62e9474fa2b6c0h,0320e70dd0e53c40ch,022fb53272c47ec0fh
 dq 067343335375ecc2bh,0dddf6366383a1b23h,0cb6fc2f555348064h,05d9e880566e55ce6h,02034c00a84e56397h,0c3a17ed60d0defa7h,0b9b4db88eb70300dh,02913f3f013d53570h
 dq 0f88074d378dfec92h,08e9e35a8d638e8d3h,0bd0411b26c75e742h,0cf93d871bc64f198h,03804efd1540761b9h,05367a0d7798f4b0ah,03d3dedeb70c6e939h,0765591916d925cffh
 dq 074537b911f9ba265h,054fe0b1131afd99ch,08c577e2976b4ce4eh,03e4fb89ebfc745cbh,0bd16627e8f1f85c0h,0f3a4510798812a0fh,0df35414d66191b78h,0893875273b00cd48h
 dq 01bb91468b6115b5ah,03794ce8574ff8599h,052d683fb17b052aah,03f268645ddd64ba3h,0abf28e77b0a1c804h,005c782dfd4a6f21ch,0867b4f8ab6adf1aeh,04decbe38584cc87ah
 dq 0976506f4ae960c95h,0cf127ff83bbdd679h,0f660263cb58a2394h,07e8d957c69b5e9aah,05a559d5453074ed9h,0daace0625e2c706ah,0c77740762bb59014h,00ad7b709ec62f49fh
 dq 06fda5200c1e45a81h,0bfebd496ddadf0bdh,087e1bfacd195c537h,092248f8fb875985eh,0007a0c46c6f0c413h,0c6f900485b237416h,0a1575789907ba826h,00ce83d352407bd8ch
 dq 05a895db19956201ch,07ed72fb23abcf0deh,00bcc0efc038393cah,0a777e2258d3ff50fh,0c05c4395040be57fh,0f6b29dbb1f09f957h,0fa45060bb1276dd0h,0c209cb33bcfc8827h
 dq 0eb70d3405cb7872dh,052bc07fd4141b060h,0164e74f91b51e701h,0f1674951374862ffh,0cb69ac41c98ba055h,085cf7d137615ee80h,0becb97dc4223edc2h,0af9759c6862c9f90h
 dq 0117a5711fef2e988h,0d7340bd755b4f651h,0000000000000009eh,03d079175421fb013h,06832e2d412df0d01h,0d684d94b9b441638h,0d56b823ec0674c6fh,069dd3178e67f5c9eh
 dq 05bf6c3d7466b96d7h,019d4256d3c8ad36bh,01bfaa476879308adh,05473751f4c78226fh,05d5b3cea65906bcch,0e78d4d59634d35aeh,068c0e34ec6173398h,00e98c911e9c27b0ch
 dq 0d5ab4771d5ea39aeh,0363796867e91140bh,0a210e4e2f9e331a1h,05db5f62817597deah,08264751263085556h,0ef08790ff622ddc7h,0e7f4665fe7404087h,05ee4d8a8c89314efh
 dq 034b43c76f4dabe76h,060dc788e54b0b9e3h,09a95ea837a8ff1f2h,075f33fb08c59c31ch,03c07c9322c4d0027h,0dd1d2eedf78cf98ch,08d011609baa7fa1bh,0847c1faa2f9d1db2h
 dq 0998b32b01699c07ch,037c0dfda6bddf025h,0fb8f1e7108d3c533h,0f7466ed899c0b702h,0ac5ea9d0275f639bh,0a87f50c6ee8ba88bh,04bd69f084b1c5ee2h,03ff794de761d38a2h
 dq 02113f21d8ec245b1h,0629938528a338e26h,0adb9f80ec6fa855bh,061308b2a7756f871h,0c387388b06382cefh,0f8a45e0038e8a076h,05a40c6bb988f567fh,0e4535cd06c38f052h
 dq 09eca993b3aafafech,0cf95526a323ded72h,071de378d018d4fa4h,0f624c17d0c5fc854h,032dfa5c6b22af0dfh,0d1b60022a924ae69h,04d162389c92a73c9h,0ec47dd9865433ac2h
 dq 06e6daedcea581dfeh,081aee6bc97d8b2beh,09e5c2608eb0cd616h,0bf4a5827076b7376h,00b6d1e66cea0562bh,0621b2f3714b55806h,0f0debd1a2b9af117h,061d73d1ed7161d62h
 dq 02afea86b3aa2c567h,0a13165c1fa0e7566h,0a9514bfe1b932869h,0375d944bdc639fe1h,0737fe68ed810d993h,028b2fbf5d721bcf6h,04baded59339452deh,0b993aeb7d634237eh
 dq 013faf039cc3c1efdh,053150cba367c6020h,02d7d11dd135fce74h,00149423059cae596h,0c85576498bfeeb00h,0630bba968142e84ah,03d45dd0f7489ec2ch,00206aef757d70464h
 dq 0931f5949a69a1fbdh,0399a27a2c5201db4h,0b1319fb8ed029e13h,0ad14fc6268410082h,01c84a4bcda7cd7c4h,0b86bb1c92d3a575fh,0e2cacc073da415a1h,05fbdca12e9003cbfh
 dq 0e4301290f8719619h,0d815286a833149feh,01bec6157625e958fh,039e97bb90fc74820h,087d0b79231926e92h,0e2e9035fbb9da51bh,0d4c4bfe6bb0133a3h,02fa1c9f44ba443d5h
 dq 0921447c28e5c64a0h,0455b6b9a00a442d6h,05478c2640950fddch,01fe261dcf50f6517h,0680792146c91ad8dh,043c2317882749c3ah,083e4228dc10006a6h,0539c49bb487f10d8h
 dq 06cfbde8cf985fc82h,0390d314360f5ffe4h,05602bc8cc5a55136h,0696eec8073227520h,089551ec6dd241981h,0244b08d20fc7a20ah,02198666ed10572c9h,0e10c07466e43658eh
 dq 0e538260191985e29h,0c6cb14f43b225541h,01c0912455fc655d8h,0f799a93067aa69feh,0fefbf39d78ebf779h,0bf8d153e53ef336fh,0dd4d4286644651c6h,05929c0d69f49e65ah
 dq 021ba0ff6135e2348h,0222358031688dd1bh,0929363bd4d71e667h,056c135ca65a09de1h,0e5e6a268472966eah,07d1ad9887b11e410h,099c3275e06e8e2bbh,0dea2b12f1f5235c8h
 dq 075b537c10d427d42h,091bf2dc59b2be035h,06125bf85b3753554h,0182fd2f956453b8ch,016bd97d9c8a04be9h,0ebab5495b1ae755ah,09fe7b60eb6ffddc8h,03f40f22aef159090h
 dq 076cb052acf54881fh,0b08725fd328bd322h,073137fc6bec144c9h,0b2da44c95a913441h,0614797a4647386bah,07f7dbe56bb6c7a47h,06fd5937ca7b83d2dh,0c9c4374aae869546h
 dq 0992c1e10e7b74356h,0457efddd478c4ad9h,0d4ae1deec185c1f1h,0f339f8cac4d37aa5h,0779da64d3c2081d6h,0239e567b4b68e12bh,0d4b4c9e258f8d7bdh,0332d1f31165ed7b0h
 dq 04966069b9c0c0885h,05c1786d437039eadh,08e0fcded5e8548b0h,0f5b02e16c5d1553ah,01adb7988a425ffdeh,02c1807864e2de594h,09a4233c006589907h,00203babe58c65ec2h
 dq 068c6e89e06db91e9h,0380e66fd62e45c48h,0312e2c58a1010033h,02a43036715c9b482h,0fb21741fca6c5065h,0d0b3e65bf2f1aa38h,0689e0db669f34d77h,02a2b9ea1b99d9c00h
 dq 0f60145f37b966269h,087588194f0c26aa3h,066193a3130861b24h,042530b6d26c92269h,0623229d0431b8967h,00f45777f5ecb3b81h,0ab4c257e6a802036h,01303f5d4855792b9h
 dq 0ab352af225ad1884h,04715d822345b0024h,032f6ec3bb8d2f52dh,029caeca5776ae6cch,0687c8d8184829d3ah,064fc8f6303e5a262h,03fa5595c857981dch,0da4c18598edadccch
 dq 0d685e88ac21d8each,05f62be6686af5536h,0fca3d83edf44803fh,09065a60abb9cff87h,0f7757c853c13c04dh,0d57d94f5ca0d0bd6h,0f06f3a149cf2b26ch,063de09a062c2b5f6h
 dq 04ff0fe7aedc2d344h,0b4fcfae13d49d9f4h,041898c61bb0e8a7eh,01e2d71f652c988d9h,064e9c8e85dd74b5eh,0895979ad388c1ed9h,06fd3e3dc9f90c4e9h,09758421eb214c559h
 dq 030ab0aed7d41e4c9h,05508ab3a4c0a310fh,0861cc910fd3f6f20h,09eb3230d66b785f5h,021d1e5c7c8aac3aeh,045ae952d4ff56bd1h,0ae888d497f16e508h,07867da4b712db8a0h
 dq 070f292540630d8b1h,0b825b5ac02a4fd6eh,08ce4ae9b3f6509e5h,084e1de0e447978adh,0db9be63d85ab231dh,088b263e6686ee5abh,0fcebc997e02dfd85h,0c71eaa7677b92acbh
 dq 0b349b6837900bc69h,0038a9346a5d1b766h,027eaf24c71c7ecf0h,063cdb6b997b58c18h,09efcd3d1a24d7d86h,0c7c3bab545c1ed1ch,010ef2f0c048df271h,007fe4bc131204d28h
 dq 0f30d4d2855e74525h,0090a447dadb57dach,09672999dd5e12b94h,0df373d206f3f8c8fh,060469e348b9dd143h,08b238c0679243735h,02467400a6c8e391dh,0349e2689a9460da2h
 dq 0b68313804098d07bh,0dab3430dcc898122h,0bd7098acf9c654a2h,0ed3efac073f303cdh,02cdb13a0b3ce400dh,0802d0b8a5e9157f1h,03de5ae713d952a37h,0d7f850d1caed8d3eh
 dq 0cbc1ddf608674ce9h,0f14f0c853a146014h,026b7c9f1537a5f0ah,0b4e706f6f2564d84h,0a4316516e154b60ch,068b620cfb992a993h,09498e587920c2383h,036ea5f0a2644b9aeh
 dq 05100841bd4610020h,0988b06ec841c1c2fh,063fbb87c2b2b0715h,011498476132c3f9ch,0f1b2053ffaedd04bh,00dbf4d22af2086f2h,0d9db2ace19000010h,096a84d449ec35095h
 dq 0ed65ad15d27a9f05h,022c3d71b2b14a946h,0fdd88c7490d19662h,05e2754f6ae8b9370h,00c54077231755b7ah,0d8ff81211c1c43d2h,06a2d018343641da2h,01fea31d449b12738h
 dq 04c1c6e3a5e92c672h,09f3c9e1f1d565969h,0300c2c94c97fa89eh,027f4d2082a675873h,00fed366f76750b3eh,03bc799e44dd25b77h,0ad4ea13342f0380ah,0b3f536565d43d6bah
 dq 0229f357018071fb7h,05038c84b15c3bb07h,0d3aabdd1029507ech,054a8962a9abc093fh,000000000006681f2h,06600000000000000h,0b898febdc2346b02h,081b450cf62618643h
 dq 0c055f28f3a40ae81h,09d4c046a0a3bef9eh,0052d84aca14fb227h,0b5290b238ea1561eh,0c0bbcc86d2726098h,0a9ce7b46829c808fh,0c64e03ff0ddfe2d6h,0e9342a3489cfd302h
 dq 03a8852d0e10fa47fh,07577353665c1f007h,0e7b07b6f7447b4d6h,0c00a26022c579421h,060250cd591e0b3aah,070b4f8e5de270c4bh,0bbc309d0cd54fe93h,0334c9907f475bbceh
 dq 08c4478df8893aa42h,04a182d27cd53555dh,0236a95a4c397ef8ch,00173541754926e00h,0bf9c99bc5f3f5be2h,0fa1b23ab9697e430h,0d91d11363d115c23h,000c4dcdb26d908ech
 dq 091c59229f05129c9h,087f6402434c86ec6h,02cff93a68e56e38dh,025b419b896a283bbh,0e97a0bbe1cb33aa7h,066efa1f341aa1ee4h,07a29fcc2c5eff048h,02a2e7ce29420109ah
 dq 0356a3097f551500fh,0d74cdbc81e6a6446h,00b7983c060fd8c99h,0592da6fce1f77778h,0786155f1aa09ef34h,0a42f9021e484b3c2h,0d276dc6fd9c7169bh,0d17e61028c1cd878h
 dq 0671ffb6a42752eb3h,08e93544daeffbb58h,0b260458c488885f2h,0d044e206044e7afdh,000726d1f8a7c6f76h,026ab6fa5e782e029h,038e0ea7a02a81a91h,05b26fa65dc8dc820h
 dq 0013bf94ade36cf6fh,0479f6c05907d1116h,0b3fcfc68f9d6a397h,04604c797375cea8dh,083f2270f327207a2h,066ab4b9d0b4984a7h,051d738cf193a2a78h,007c2de751670070ah
 dq 0c982c11e9e9aadc5h,07734d435c788c49ch,098cfeab39c24f6bfh,021f5cbef726c4edah,0516bafd99da8269eh,0dcc58d65fd2ce1dbh,0058d1ea712a695eeh,07ee5ce87d8473917h
 dq 0a5dd4117f96cfb89h,0a2959a0d3de68ad7h,01cb3f19c8676dc7eh,0381abed21554789ch,0cfb2ac61660d77feh,04f15dfa2fd10fd39h,0ee71c35d6aec5b07h,0a8fa537d01ed2156h
 dq 0219c1eb4762e6a8bh,03da078e49e64fbc0h,0495ff8d8df389423h,03c7e4aca04045c75h,06f65b6880da5a7fdh,01f6d9f1a0dc6c81bh,0daf9033dce1f136dh,06706d736660d83c5h
 dq 01460c7ff23aea5c8h,070b4fa994a6330cdh,09ecddf0d9cf087fdh,097417efcacd74cf6h,08479dcaf88eb1693h,06209c44fed9faf5fh,06e0d9e986a58d1cdh,0264eeb66ab3257c9h
 dq 0c48cc201adfe17f3h,03904c2ac550106bah,0418d0cc15fce1cach,0b831511c672cfd93h,0fe1e0a7bdeebe6afh,062af5ad219aace58h,03171cf15a439b75bh,03f73c0227691cfdah
 dq 0fdf78edd8046065bh,0081d925b6ea7cf7bh,04a44a83ab1c11fe0h,0f0434c83f6db8d9ah,0704f9fe6551dc1f5h,07468e48af9311892h,00f3897e74e644d80h,05298563d0d084beeh
 dq 0c4ed63bd81d0e6fah,0dbdd0465e03e6a30h,0a968fb7dfc66cca8h,047c64fd9dc469507h,051fd77932c30133ah,0630f821b403ff750h,08db0dab016262f2ah,05654ae74a87dbf58h
 dq 03b035adb239e04a8h,0422953c4fe9b8550h,0a2d6d98f1f360ef1h,094885af29b181ae5h,0ab32d3f436d02c48h,03d8cbc8d2ff82209h,08bec57b7b67361b2h,0aa05065fdbf66025h
 dq 0163863c21876e46fh,07434bf7e39f9c126h,0ca0d2a3fc8409806h,0e5f1399fe80cb76eh,0c20635d9552626c4h,00042490708be96d5h,04aebdae09e1fe0d0h,08405f0105418410ch
 dq 0dd08213f3f6a94dfh,033664c363ca37eb6h,024bef14518f66731h,0d4061ca8dbb328dah,0ad4a67b69ab6af19h,053328ef4c4eaa6d2h,0eba89074de04ab3bh,060b8859effb0c8e7h
 dq 0220d6756ef66e18dh,0da9b1970860e97c7h,0d4a78126e72009a7h,06199602cac12a7aah,0f10978c8dcfa7a11h,09541739c0f4e8752h,0a89ab6b1cc3ce1c2h,0a84e82dc9f48b7f8h
 dq 003c9597558c8d1e0h,067a64b24a821bd07h,0ad6931a1ed6e841ch,023e4e62cafeb4f2fh,05ee60afa911862eeh,04ff500ce0ee2fb97h,0341665245c3b4c7ah,04bf7e8755efdb288h
 dq 03e8493855032e4b5h,076d2afe8d3a8e565h,05e0e0c8bfa9e7a54h,0b6572601d814a393h,0b283c4c3704d1a8ah,097b982e49425b3c3h,05b0d15ed429386aah,0b01066e074c24429h
 dq 0fe78ea998ec15ba6h,02a461d5e96ed4790h,095e70777e9cc5462h,090f880a6eb27b4dah,02c2fe2b9f4ddb63fh,0975cf46f17bf37b9h,0a9c173d2c81bf8cfh,0217b10679608dea8h
 dq 038712c1dbdc3d0a5h,0b57d133d16152e71h,07669c8dedc784415h,0aa3e04fe96602f60h,052a937bbc101d1deh,0a9ca49fd2b15e01dh,077d34710cd2040e4h,0f30f91ef2215ea40h
 dq 00e6af0f4490a2e52h,0fc5338e0f73dfff3h,0ab6b6ca1e8faea2fh,0cf09b6378d4bd107h,09afd6e62532ea037h,0c70698cd80c07e5ah,01a8242beac7ecd36h,0dcd8d8dfa01e14d7h
 dq 09f112a4bfb48f601h,0a83202a77610717dh,05cdaef53c6f964edh,082b2cc07af0c7c20h,008464e70bc483b19h,0b979fffe83ef39e6h,07ff55a9364195476h,00000000000000070h
 dq 02300000000000000h,0026543eae5e45a7ch,08e9c9ff4a48686b8h,061af7da61123607fh,0d46a9144a9cb0a6ch,008fa4b34ee2a6266h,04a1dcbe8ba1d85b8h,00e7de47904854857h
 dq 032764145363f5e86h,0170b1bc6764ac998h,09fed65809f8c3703h,04ee2d964e0a13ce7h,0c184f062a1f5290ch,0121efc8c4c270a6dh,0fb27141016d6a5f7h,0c7711bd577e309b0h
 dq 056ab9fe63cf7479bh,0162cf28f99595c68h,03076c032362c7c83h,09d23c689be1f8769h,08fe99b0d717c94ddh,0d7138c7bc657706fh,016893ae6731eb20bh,0bf61dc16ecc90692h
 dq 07c483d17119d6fb6h,0fdf4b894c0dc581bh,0ac9390d1ea24e0f7h,095a6623ccaf5b46ch,02b51ec5e8e2383bch,0cae5f9ae0db58890h,0014fc714c388767bh,0a263660a8f01b3e7h
 dq 0c6d62b5a100b0e6dh,015c9cddf37e375bch,0103fa78fc2017cfbh,08562c8fe2d230f81h,0c00a4c52f9770247h,0e5625f7ad007d4b7h,0499f96dcb977066fh,00c71079f731b574ah
 dq 06e5afa72bac9aa76h,0f515563a7da73bddh,02bfc305d95bd4172h,0cab3467329fbd4beh,0e206c91e668fd495h,06ba4ac19c4e62e3fh,0e9df0236012b476ah,049783eea20ab971bh
 dq 07e63ad8bbe3bd7dch,0bc697a4b0eb31cfch,038c517417d541e0bh,042897bb688a2a9e3h,07b3806c9cd57d878h,00bfa563ff3a3bb67h,0ff5bb4fb2eea5471h,083da985c28caf662h
 dq 04caf402071b4ab0bh,0d11afd841ed0c620h,082ab0ff03b4ca08dh,03ee48fcab54e7ee3h,06c797814dbcfa5e7h,0866f3d920a461b0eh,08b54f32f8c96d47fh,088a0c13da299b05ah
 dq 0645b5c09ccc3f883h,039f83a62ac5cb81bh,08aa14a88e307fd57h,0754a45f1d9474560h,00944cee44190e2a7h,0f3191724f67e4d01h,0a0b9478119369d63h,0702c9ec4df36c80fh
 dq 0616b90a1132d5a98h,0513cccca96e696f6h,07263cbff20e64632h,09bb973f01683d3a8h,0c36477a4bd5b0e93h,094cc5e8cdfceb945h,056a9f59fddb151d2h,022575a32a4d8438fh
 dq 08c35b9cfdfaa4e93h,047eeae5f4dfb23e1h,020df998d3fbc94a4h,0be05bdc60e46416eh,05260a1958bb80f6ch,07d4efb1f371e31d6h,035efcc9dfb99a77dh,06bd382523c20ac0dh
 dq 06cc86c6a56e63071h,0ffcf78bf22278252h,0624633b13d21c1b5h,0fb9fa6dc5fdd4d80h,06c271495364a27d7h,0b1895f3eaf8ea481h,0fd00952c73beb21ch,08c38d45b1ecdf44eh
 dq 0e680e03c3200199ch,0a0acf5e7adf6a697h,0ea7a15761fd8d356h,05867ab8572f21d20h,02b3c8624cafe27e7h,0f14ebdaffce278d3h,0160f863fa63fa14ah,051dfd51defba964ah
 dq 0ad3c82808264ecb6h,07da92af38941ab4eh,0e462fe79e24e702dh,092576374df773d89h,0e69ac773ef3e1101h,04d0bbacee157d5ebh,09aeedeecb2685a42h,0b595d94e990e0a38h
 dq 0a6e0ac6e6db4174bh,0ba533b6c4662d267h,028705e1bf46acc04h,0c9c4b20b54d9458bh,0221e958f9dc6966dh,05115fed71e097ee9h,095ab868f2332b197h,0e20a634b0cfdcbe8h
 dq 0675d241e3f04a190h,0288601ba7fd1631bh,09330bc01f7af4f7eh,0c4313deaf3437580h,0a78b3d700093d876h,0a58d24de172f41e1h,01f5d11798f6d61d1h,097b829184eba8069h
 dq 02a975289284f3db0h,005d2eed7180895e3h,08d5f50e48a527100h,0d7a557e301a571b0h,0998e1d51c0475605h,0f1b063a3ca39a370h,0237ed8885daca6d3h,000e958d923e44881h
 dq 0a4f5346f63282edeh,0661b44e0a78ba1c0h,0124e1a05f409a05eh,0408b510baa7bf753h,04d894c7901fd1ddfh,0169d6fcc0458936dh,00e51ab7bc4c4c661h,0df073d8d8931eeabh
 dq 01dc94903d3c37db0h,092df9a0e01620733h,06b00179445ee9e66h,0f7446e9fce265165h,0eda443d5e11da8eah,0a554535b1b57c164h,008e03e9620ddd4ach,09cd877d0602a1894h
 dq 0859007efbee44923h,072f7b4cc4280e229h,036fff3e1c3892379h,0a2f6a459ea2503c7h,00e34aac1b75b3b0ch,0924323593ff1fca6h,0cd0a813c5aa6dd61h,08e9a790ece0eba39h
 dq 00bd7c905ece4af17h,0c5046c2bf459ef51h,073d459c1f5013d6bh,019e4a010df085ef3h,08614b7a37c7d2d1ah,0c710370c289a3ef5h,0b61358dbfab3b907h,04adefac6d9779451h
 dq 01686a7015d0a2094h,077b5d9227bfce119h,0eb2c438b0881a9dah,03621c9fcb9282c15h,08ca726d909e40de7h,08b7d07df7143c0e3h,03157217c2e08020dh,0aa0f22436a03d618h
 dq 03a73133f9ff38bd7h,0818436611dbf757ah,03cbac0c738c12696h,0915b393897772211h,00ae88eadb056f96ch,05f4437af1c1e8b74h,022b7feed22563e90h,07be070785a62c8adh
 dq 05d90776174817431h,00e30e5b26cc654d3h,0ab78b0ad3e4bb83fh,01d21ab0b2cf006deh,098225dc2025b185eh,0ee59c256841dae2dh,0a7b1ba7dd428c7dch,04a0ee5a71492807eh
 dq 067467540f6c369e2h,0ed9db589ba1ead08h,00000000000142176h,0cc27f5503a4a0000h,049da2fbe2a187abeh,0b4a4488e6997cf44h,068e8ab554ae50c10h,09bd7b8fb99fa850eh
 dq 0d43cb0a15a565a4fh,00d825dfb169258c2h,0896b7496b8fabe1ah,08a172f53b0f3f293h,02ab4663b1f3fd4e2h,0988b6a865fe3e751h,0096c9e581264c3c7h,0ddadb05be4f0d5d4h
 dq 09bcb0fdee5c00025h,0783d912922e8d47fh,0349f74687fc450bfh,0e5d51d0f0c37776ch,02fa0f24105b100a0h,042d83ba26ab52676h,02864faa2faa3b991h,0030361e890a426a6h
 dq 0a7a73d6f1365fd15h,0d3c3d1e1525f0e4ah,003e415a4cebe77f1h,05d943c0e23067a21h,0a0c15e39d989674eh,0582a5c47624a851ch,03e8b6959ac996aech,08cd6b4b299b86efch
 dq 09a52cf0e132bc94ah,0eaa2231ba3d2cd86h,0062145b3d41098fbh,06383605cbee7a11dh,09e751a34ff5c9dc5h,0bca069230590f8b1h,00272c12d83d9889fh,08b03ee78979ef62ah
 dq 07cb9f6a50bdb84b6h,008079230269e3798h,0f79b62082861c736h,0cfefb0c1269c097bh,0b3a4897f37d5ced1h,02f52f68f135f2a1fh,080ff79d5dac6368ch,09598ca3aff1586b5h
 dq 0c5a890cc04297a64h,07f20f3b64185c770h,033cbe406ff83e1bch,0fc9a19848055985dh,0876d7cfb7aaa1170h,0bbeba45245debddch,0cbed6f69fe327594h,0e9871a694947ae24h
 dq 0d0f15ceabbbd4cf1h,02e56208352a21e29h,0a805c76ee01eb980h,0c4cb3dc2df74864dh,0e4605d2771f75d34h,01677c0298079e71bh,02ddcc82f0daf0623h,03ecb50c787feb3d0h
 dq 09943957a20419f04h,0085234888021de47h,0ad0ed5f6c459fe96h,0bf5e37183048e305h,0c8f93133c9bccde3h,0f33b6ca97ee98d50h,02e3440c0cd4751bbh,042853753d779a394h
 dq 0a3c78a52ac52d280h,000206c199d61fbb5h,0b8174a225b0a16c0h,0c99fed3bf73d2e48h,01d809ff885eb6227h,049357e38754844e2h,04dcc5be5aede301dh,037f31fc14b1c81c9h
 dq 037cd246044d8bdc7h,0c3aae94c3f861974h,0dfc7e11c9dd57380h,01d5425bcb8e53b42h,05af3d4ed5f39c9fah,01fe7ae2c3d7eae32h,00bc8a936307bca7dh,021260a06470da2d4h
 dq 07b8439c7906eb3b5h,0009877a20abbaac9h,0acd3c872706882a2h,057dce19757f9cc06h,09ad5db2f2c957af6h,0337e13f0b6533668h,00f295395788e81c1h,010fe41dbf892073bh
 dq 0cd098568702e7e8eh,0b33d8576f076d4ceh,01bd773b668c49b87h,0f33c9e46347aaa6ch,02b4765604a2a9739h,0ef6a657651384efdh,0ca4e4ede793c58cfh,0899bf54201ed7f69h
 dq 0c17fb69f93fe024dh,05f8fb4b6b04ee3bdh,048e3ef3c5057f2ffh,04a1a0bd9be5b0120h,0b9ab36df2666d000h,06cdfc4dd21fcef6eh,09b3a847b95bc50d9h,00fadb9ae2cecdd6dh
 dq 0c19555fa7cf4af6dh,08795b6becf5a9f43h,0060156315cc453a6h,06585ebe744538e07h,01b93e6f0e1a584ach,08a1f4297a7c320b7h,0f0c9f6bd4c5332e8h,03ee2b5ef26da8555h
 dq 0277655f3c7d3f408h,09150db1f5dbbcaabh,0100a1eebeb5f56e3h,04839aa8ea001c938h,0c0ec71f1c471166bh,08f1d821bc81644f9h,0bf6064f2750e408fh,08766d7d3fa5a0619h
 dq 0efd94fc1902f09ebh,0967839d589851d7ah,08894bf919a44e790h,0833ea9c72811775ch,0ddbfd03c4f6b3202h,0bbfe2eabcfab49f0h,0139aa80731390f45h,03b9cc46a28a56dfah
 dq 07f63b35ef5786ac2h,0099a4e59c7df5d31h,09052a27c7853f690h,05facab5d2a3c8bd1h,064d109bcc5d830f9h,09e5e93398bce1151h,0d4b9b47e7e983482h,0ba96ed8070f91abfh
 dq 0b6c33bc99780e110h,022fce85047aacf63h,03ba81def097b66dbh,04a9e7a14eb6ecf39h,0bea627b824bde017h,090a0e4208f2c78fah,01c0cd82361060addh,0516f8cc900383196h
 dq 0fb02495388ec5e43h,0fc5b3633b799c11eh,0378c42fc23a461fch,0a0795681f6f80de6h,08740d2cdfc2dc0bch,0ee6bc962d00a3a77h,02f6a9e8095133489h,0502fa462beb71f26h
 dq 0b624ade7eb28e0ach,0ac04fdbd161abb42h,071ac78352cb51870h,0577f29d50173d3f9h,0dcaf266ad9d8d181h,05ca2c6ef5af703f5h,0cc103df1d1863ee2h,03f197e90d0720ccfh
 dq 08c6a3865380c7f2ch,02fc0f60251213213h,096655e77ced51838h,06b288712b6f9e565h,0b87e58eaa97fda2dh,0272c41d5efb261bch,0256961e6097ba024h,0cdf85fdc062f72cfh
 dq 0ec425d2845eb6612h,09d591cd7d2b6e70ah,0e18f5f3c09245440h,061f1a84b622564deh,0cfc2cb2633a1dd0ch,06ebe9c9001d92bfeh,09db4bf7c1932048ch,0551b06ca492637fbh
 dq 050415ea0448139bbh,035bbae179e72f5e0h,075048e476cf0ece1h,0d359422e8ebcf4f8h,02f7436edbdfa008ah,089dd1dc6810d5204h,05a8388ac37fce4b0h,058a3c090cb2f6f66h
 dq 05517fa612931574eh,0d97d0f782df36d9bh,0d4bb4d54d8b6cc97h,0b6ae5360fa92b35ah,041c1d023a3a12dceh,0d8f525359bd34eaeh,008a38b971b3a9cd0h,0daabcdd9b2a632dfh
 dq 0155b9d67a306531ah,09103890d7634e03ah,0c5d5fcdc581a303fh,06e801036a354ec9ch,08a13c3be90d476b9h,0c850fdeec45fa984h,0c47dc0a1f4350631h,04c15c0ef2be306b4h
 dq 06ad478600f16ca21h,09a0f28fa918ca29bh,0274a37232c9f0a4dh,05f46891a987314f0h,065cba6c0a2517d16h,0c85d1cc4b91eaba0h,070d479ec3fc2a9abh,0558cdd0cb55725f2h
 dq 0f196b800b260596ah,00dc45efe953ae17eh,0c964c9e0164f0ba5h,031117fc7fa30d077h,0af793b7d77aeeb82h,02befcdb8d89f2df7h,02567cdb5bc78fcf2h,0b456b83878fcc140h
 dq 03b964361afe9d0c3h,0e4c811a1c239a4a9h,01c9fc5bdb36c4a09h,0430211eca7eee580h,0a4bf6acba58770a0h,0e8b5f0d21dd42e14h,0d923e8b9d9ee3ee7h,0de8463fbe098f93ah
 dq 0d8245d98f2d9b5cbh,00067246617e41ccdh,0b400a60b31050000h,0f7fc25cd72483250h,0ecc811733b8b9de7h,0bbc82b180b80a5c3h,022b4b74cb991fe7eh,06c24edc1bbbf5d80h
 dq 0bec1a4918b705e87h,07f5a14d83bd61ae0h,061c7d1a73130d723h,0d5b5d6b9bcfcc15bh,04841bb242910283ch,0701d1c0277389a28h,0090a800458a9f6c4h,0608e00e16005266bh
 dq 05c3d11c16ffac07fh,0c5cf8be58f52c94dh,044812671a6d09c79h,0c25efab3666d6f9dh,09ec70a2a644c22b5h,020dbc085db6bae25h,0fb279f07bb8bd55bh,0a0647ec1caa65852h
 dq 03e941fbf19424b76h,0bef34cf4f2a837b2h,06b007641effb0a7bh,0e5a9d979ce62c0fch,017beb4bbb27d2d9eh,0c03abcab2b95a684h,0ca7a8a94a1bafa09h,0944034bbae98fbdbh
 dq 0c8ec82f2b8c8fd58h,0581fa68b7059fd6fh,05f4407323e69d18ah,0d259e1e9684e1ebbh,0bcc9477452a576c5h,0c21bdf2c0b2eaff2h,0bd9a0da4f83e175bh,09e660466dd6b96bfh
 dq 018ec13176599b967h,081aba967f729456fh,08f202c7d4e088e99h,0e54abd395a066c32h,0b23223dfa63d9074h,00a7e92d3e0b17923h,043c7e0b8ec205fbah,0032634790322936dh
 dq 075ea40cbcd12734eh,0794de0a716e3e5e2h,0d52136f947c01f29h,04efe64ac30b6bf20h,008b745b402002810h,00f823450b2d06534h,0caffa58f4f9cbceah,0d8405a3159346068h
 dq 00b9e86b70af4c0f4h,0c95feb99992be922h,0e265d43da4c1f8a4h,02b009465b47826e0h,0a5c0de7434664449h,077d1e0c4af0eaa46h,0283fbf2fb7468265h,02f909f9227d64dc4h
 dq 07ced8a955814a431h,031b198e7ccda36f4h,0b73eada8b6afd17fh,0c2a49c3ab2a9c215h,0fd1f2c065d380039h,0724a2f52b07a3cedh,0c652eb68216a18cch,007c115a00550853ah
 dq 05bcadac1c3d5be6eh,02ead748850d4e108h,06a1b815ad04f1e53h,098a2250d0581b244h,0289e3a52ad0c8abfh,047b1b81615a1f257h,083391404f018ce04h,08132d23ca2f2f639h
 dq 0758d4321b78970beh,05988a10f1a9e3958h,030c6ffc46487342ah,0e71b4b37cc39cef6h,02c706580c7df0ed9h,0fe4b9984eef38686h,0db34a4da95e6f4bfh,07565edec22adc081h
 dq 0c39967d9ec9e0c3fh,0c5521a1489a890bbh,09b76265949a238deh,010c10574cc9f9377h,0859269d1ab29f4c6h,05026a66a99f4b0f6h,005497927e46433d0h,07360e08609df6163h
 dq 0a4a5f82d205e1778h,019e20b4df64b8f26h,0281401af9b44478ah,0ea1f1d5d70889766h,0b6d2ed0efcaefe91h,0fbda4e08298e9ab3h,0ae4a1f93b49c4bbdh,0fbee148bf1f4d1dfh
 dq 0fd338fe94b299324h,04c69b97a71d82d6eh,09cadd53c58fe0d5fh,08c8eabaaa44f0b61h,0af66c555a1743486h,0e53343ce1f56c726h,0e0200c1fdcb83127h,0695db10f8dc7ddadh
 dq 02516cce31c275460h,025d1e9b58c98cbbah,0e7cbfee5600ed354h,02a1d0de2a2906a8dh,047229653f1b4094fh,0cf0dbb0ed1570334h,0a45009f1c2d9372dh,003e797a256a60182h
 dq 05700216ad1ae23f9h,01fa06e912acac3eah,092d83407c1375defh,0b720cc5a9a74445bh,0b5638dbbb171ff40h,02b1c8373ee2702a1h,0fe679b919d153f54h,01460142b97105625h
 dq 0131ad7ecacb8b25ah,0ea7c0b8975016e10h,02e2da27649f375f8h,06319a2e61b14a760h,074a6955bcca7af88h,0ee7939944f8879f7h,0f50affcaa58b731fh,0b7d27ff52e6454d7h
 dq 0c6e1f9f7845541c3h,05ec29d454517ae3eh,0e2b975c7523b9723h,0234ba16a3e2bbc48h,066fccdb0c4487e24h,07edb0a86f3b75adah,016c7392fd4bbb0bfh,0bc9510f64647416eh
 dq 078618779846c6419h,021cdb8ea5226d558h,083f4253f747a353eh,0abed79f84182ab1fh,0cb585c0656510464h,0eed319a31eafadd8h,04159977f2c37273dh,09c6ca99f058969f0h
 dq 0d1bbfd9edb79513dh,0989d2af08fefa8f5h,00c66b097cdfb65dbh,0700e31cbc55e2542h,069e24c6f4d1aa20eh,011f888c9f99d46f3h,06b00a82b00d1ca9fh,082c93282f0424bb1h
 dq 0a9a9104f07495754h,0bac85bb18b0e4daah,0a69f73a99356ee23h,08075da6773be284eh,0fecb4abe2a0aa043h,0add66eaf08ae4e13h,0f0848b22e37ed359h,0814209bf34dd3f7fh
 dq 0f723941df7086014h,065bdc0dc9a09302eh,0afb471867daa7814h,01a8b1e961c63ac42h,0f11d42bc8f9ba832h,0765057ca7dc4f80dh,0a169e2eea10fdd95h,08e9f451ef96c945bh
 dq 0e5144c79eaa842a0h,0f459d434270fb912h,088d98854282a25f4h,09bda6cc65bba6961h,0ab41bbe22840b188h,0f6549ff4e1162136h,0adc955b594e934f7h,0c17586ce89b9dde1h
 dq 0c39b2d4b3fbb5948h,069726d020fdadf18h,0ff67ab28d67baa3dh,0c42b20a36dcdd94ah,0368a1a317385c2f5h,0887f3973d9755dc7h,06e0666a556d09b2ch,0acc016732e21c447h
 dq 09e16ec8d862a3c25h,0ebe0f5af9835997bh,028a3d32fcf3ba8d4h,08df46b61d6329d73h,04f1f2db90c7e8589h,0a404f4792e5b0771h,0d41d9cf7a58e5e87h,0021651ca4de94ef1h
 dq 0ee68baece2362f1eh,057e7169ecca13be3h,0198951683e2730e8h,0284c9db07c68633bh,080237f2f82a0d7a1h,0e5e6965ad3cba2c9h,000000089c97a5972h,0f8e26eda752c0000h
 dq 0312f95634e502396h,068edbf587f37c092h,00edadc3a667aaef5h,072db5952889446deh,0cdc64b6762a0855dh,0708fb474b3c5fde9h,0eda5b21b577e6ac9h,027153a0f54d0c356h
 dq 0e8bfb34efa00fbbdh,0370ec14e9afa5561h,03dc265e9156c492eh,0f27be995de0cc8b2h,0912463488065e7aah,02d63e6d994fbee29h,0c4c55ec9b02fefdah,05a058fa72e82bd7ch
 dq 0d6657f00362d1426h,06e498b6b0dee8cf2h,07a66a077c99504bch,01303b678e0d742a1h,0f545f678e998d541h,0c8a056cecbd41ba4h,07d0dd04fffe2d7aah,0941dfd9c5429ad5ch
 dq 0348d1044d17cbbd9h,09bc9a64f14fd2e45h,053c6dbddc62a0ad7h,01e3615f9914b254eh,0fb5dbbec62b64ac1h,0933e82aae4e85cdah,0eb97d443ac597ce2h,02f5f2ae7fa1a021ah
 dq 000de85bede73ff2fh,0c192b9de6a0924c3h,042cfe3e5ff55c5fdh,03f3f6861f1855a5dh,0b552d68c85d7e255h,00ae83677eb047c9dh,0f6ccd72d10e63438h,090f6fb82bfe8e36eh
 dq 03c70f9b044de80f8h,017c775b3e0dcf154h,0120a688fc6de4ee4h,07d31a2483d77e15ch,035287386dc5d38c1h,08c58be6060f1ba2dh,08fae3650ccfbe6a5h,0bace664e551d3f1dh
 dq 07c49476f655c890eh,0e6327cdfac02e5a1h,0e74b316a494f4f28h,01591d42955b4c863h,08665bead49362b66h,0dd7798b38e143c00h,0b09c5b7e8cad3df6h,072ec35ae1aedac0ch
 dq 02e143bcae2442ed1h,07318be458204a600h,0c788e43771d08ca5h,06fab2ab94e2823dah,0f43ddf96a24b929ah,042cb6988c43ef3bah,0efcd5e7bc04f5e2bh,047e137fff40cc689h
 dq 07909aa92ba2c1415h,07d95830569f4079bh,0eacd9e4c7ca5246ah,0693382a9848d7708h,050aa41c212b6b23fh,018a18bbc2270a355h,03d93061814e70734h,0e9ffad05460b61e8h
 dq 08e73c97792a53208h,06e900f31259b0544h,0ce13c4f096d7764bh,0b255d54035b15c42h,02cd11126723d86bfh,07a482cbb77b201bbh,0d46f6f97d9ec18bfh,0ef5d1da3604a1cf6h
 dq 0b63bedbc42914b20h,0bd3c8fa9ca33c154h,00c708d37557a066dh,00be296746e3e273ch,0ebf2882ebc52149dh,04672afe76b22bb70h,080f1a56d8dfcddbah,077a01f21d0dd7ac4h
 dq 07f81459c1ff91d4ch,0f1e480d2d0e5d040h,0b13f78b42d26ac1ch,0e82358eec6203a35h,04f757c1ac2931bebh,00fd85a3ef36be337h,035ef13ddc54b0229h,070faf2fa8a053c4bh
 dq 007a46259d83a6067h,02d1bc99ad37056bbh,00f90e85c4506e8ceh,0b252da2ffab984d6h,08e207a58abb56b2fh,0f6b7b6f6bda45e2eh,01d70181e36e7ece6h,02bc522cb376161a3h
 dq 03621596b5bd86cb5h,098b4b61b020b93c9h,01b3b8eb9509ecb1ah,0d4f68eeaa44399f3h,01605e092051c8bcch,081b92d7d64935a6dh,0633590d64b0ec102h,08d66a0dc06dcddaah
 dq 017ce44d3d0e7cabdh,0d0135e6643ad683dh,009c22eab093771e4h,05e67b983abcf6e9fh,05b428c2d5348eeceh,0eca65aa0f855c304h,0c4519b22b0cc17d0h,0dbfbdc9b63c4e737h
 dq 08f8fb4045bfadad1h,02d44a695f8c5c741h,0c44f8ef7e1f259b1h,07f65eb81f0befc7ch,0a6167fbb94a10101h,0c2113c337054f0eah,0200d66cc75d90995h,03ac6659bba576ebch
 dq 054cef0d0886245ddh,015b6ea651a3f9bd1h,07d720663b37190aeh,0f0146f4f8c9e609eh,06036932a5d1a31e6h,0588deb1622f5189fh,0ef36ae7da987b5c2h,0d58682d4f82240f9h
 dq 005f21c6a3e790b01h,00c8ddc4f57918f53h,02a79a84f58dc2522h,0f6324389cab1f899h,00b185d9a16d82db9h,0ef418ccbeda8d627h,010d530126b2641fch,09842fafe65f3186fh
 dq 01a2552c36dcd59d3h,0f2db112d5742ffe0h,065f419fe8bb37612h,0e02e4e5f0df1146eh,0e93bc97f36b173a1h,005d12f49feee0de1h,008e1ebc02c960c3dh,0c3122bb8d89f131eh
 dq 095711e4ce4b4c63fh,015104cdf972ad33bh,07e2931d9c047cb97h,06b1ce2b2c103f42eh,05d40017ee0ac48bfh,0c6060cba6f93510ah,0222d33f96635a7b4h,06c2ac7605a455a7ch
 dq 024927fb3f2a65cafh,069adde59ec909f62h,0beb189afcbaa0579h,01c203c56e3ccfcffh,081ddc6464b30bb7bh,0952a53fb8f440b3fh,00e2a2ea916a29b15h,0fd53c005221bb0aeh
 dq 01543ef81f85c6583h,07b8e000a9529f8bdh,0f65f7aa8a8dc532fh,049e453020a6ce5f7h,0691de97540c1c40ah,0719a805dec075db9h,04b475b4709df1cddh,06b10d26e774e6ca2h
 dq 084208f11f5d36cebh,08cd6af1c08271a67h,0f412283b09545959h,0377090b8131780dah,0d1db1ad4339ed874h,0d61c76f24a3c8d98h,04d2a8ee6b716879bh,01f655a33e46d3442h
 dq 0ed7a505f928d1ae3h,08682505f3a2ab786h,034f92e3000a593c0h,007cf54a9cb5f06deh,0b3574b729efcecf8h,00f85f724b3861d93h,01c75701a3cfe31c1h,03ae3548322925ef5h
 dq 0c79671d89f9cb6b0h,05ab1dad9508f0ad5h,06c28b241a3d08f7bh,0d15ea4d84dc03b1bh,04db442a1f3b452a6h,000004a88d17dfde5h,00000000000000000h,07a575027e1010000h
 dq 0b344efd13c4c5e73h,0aa932b3c3043c0d1h,0ea05beea54bdf529h,08d54854b50abf7cfh,0433eef491fef2a03h,071efa070f949159bh,0a57215c6f77b4ea8h,0fad5eb54a6694d8ch
 dq 05b5a054547963361h,0e061d10775de8b69h,0742c7715ba601b8ah,0e236ab7109994cf5h,05efee7c66c884dd7h,0102831ad9af63ceeh,07432b9bc7e98e00eh,00c9450f5b424c8aah
 dq 008a833a318a7a8e5h,0b0b7826473d72e8dh,013f58b03f66e9506h,0b0b491b44a9b9cb4h,0351496d64b1ecceah,0dd942a54a57b2b43h,0b847c5877d8eadadh,0be0d9856d63531d6h
 dq 0ec4eaaa626e2b380h,06539a21d60373090h,032c57961a3484c35h,05adf9a2c79d44d34h,0d71f95d5aa73e9e2h,067993aed375db354h,05101ee35f20ca496h,099901025c267f25bh
 dq 07e1a99a8e819c196h,01e592534ea58a856h,0a399fb888a545f05h,0fef09de5fd068ea0h,0ae83baed91f878edh,0bf95e0ceb70adec1h,056a23378e8d7bd1dh,0ac71e9af28e9219bh
 dq 095ec6577ac88c585h,0b8d226e02adee799h,0257f3fa292f927e7h,08401c07cf5422fd9h,0b47d1a5e70423582h,0ada7f3456ca7ecadh,055a931e8f5158374h,07e26a569cf9f443fh
 dq 0832e9a792d3e2615h,007126d5c8950ab02h,032f7e4b487b7c3aeh,0f16b774a2c6970efh,062aea2c1e258e65ch,03ef103bda2426e1fh,088cc62d1d2f57323h,0b772b10e52ff477bh
 dq 005eb3e894fd97699h,06f2e35c82d8300a0h,045196c9038467144h,0af73718e2833f42ch,097f451f0bec59d3ah,06223ed50cb851571h,0c03893837d6bf27ah,036536ec7021fc95dh
 dq 03a01ef09d5f58d8bh,05af03193395c4469h,0d9f2d80132e2fe49h,0a881e6654234d556h,0a76083a40ec3bf69h,01da65658def633bfh,06fe0d7c2f03360d3h,0800b271ef6ceeca8h
 dq 03a6e95c3cd81e66dh,003edac45b7035c3ah,098f90713af7351c3h,0605ffc62fbb8f28dh,0289da83f1b938533h,07391e167adaed98ch,01fd754b4347e12dch,06a5bff95700b6d88h
 dq 02a26041826e9a37ch,05419b664a8e70c65h,08dc2a47df6b8c5ebh,0927d05a98cd2bf51h,05a9d4cbc597a8356h,0ebd2c81473d851b9h,0b7e9c2be2e681c06h,0b77212244f83cc67h
 dq 05048064bd7d52741h,00929c6e161c6a59ah,07b5346cfbe335542h,0c6ead64ba420c694h,03a5a265a3aea14bbh,08ec1f0b5de831ff0h,0e9816fe1f06bfc33h,0918245d72402dbcfh
 dq 0598b519b90083f49h,0e8a3e79c7f9ddd5ch,0a8145d02e4e2eacah,072f7c9af6a6cb923h,08a2dd75a9c2e9a8eh,0702bcff59de68e63h,0b2d8204a670c8339h,042d10fcf8a4525a1h
 dq 0bdbad36d3c6beba8h,01cc121df8ed1020eh,006e68d99ddfe9490h,0fa106a864aaab5b5h,058b497fd95ecdf15h,0483a76e9eea5485fh,0d6d8027b425f8a49h,0c48b7fb80cae4600h
 dq 0d9d7c4bb38e01c6ch,0a32d10533b2dddceh,0a586988be018e8e5h,0b49e18ccea80a453h,021f677b4025d21d2h,08ff3d19a9d2d766ch,0e459bd06a39a24e6h,04d0497543088297ah
 dq 0274a0ca4d67ecee6h,0d9ceac77b99942b5h,05ac25a71cb073d9ah,0896ed543b6074c87h,02affbe9b6dc19ca6h,079c308467582a6c1h,0bda3e322ea414f6dh,03eeea963dbfd5d58h
 dq 0851a918fa4c5690ah,09ee5eba69c09a3c5h,05abe24c743e740d0h,09e4b25b51d0112ech,0e189ba4469573c4ah,03f237213cf857f57h,083ab6948f52e173ch,090a3ea46dd20c435h
 dq 0a530f12f201b48b0h,083fb38cdf11ce21ah,05885b96891779fbbh,001e20b75f1f27466h,0403713eea66e116fh,0cf445a9fee33783eh,0911dec90e89fda3dh,00000000000000000h
 dq 0614c7b0100000000h,0e2502460eccb84e6h,013cdb8283c142ed6h,0111e60a25eecce60h,0cfbf1d4d8912eac6h,0e1b4a5ce1a4d328ah,034ddec577873e5c2h,0fce53f6f6e58a94ah
 dq 04f0686c6dbf14baeh,0f84d7db089dac799h,00e6125e3c812d959h,06ae99c93073d418ah,03deb4f61d3a5c7d6h,04306540bbba1b697h,0a8a50b5488ed194dh,0f51b4afdb9f5e8cfh
 dq 0b609b76fee5d5121h,0c152561a80369f2ch,0fa7eb5d9bc9cc5c9h,0bec698921e17157ah,0b3aa61e419ebac15h,075c60299e9d17948h,0e5e9411d774380afh,0e473323f80c06e2ch
 dq 0baafec8355800de2h,0bdb230e02093f38dh,0a1c6de550f7da5c8h,0090bbbdae7bececeh,07b1f4eab20374810h,08c251da4944b0a59h,077b48dad27c51652h,0a9d0ca39de463c81h
 dq 0955537f6660baf0ah,008a6eae528ce4a09h,0f9d5815665501c79h,0ef305a3e7c91a5d8h,03857e4a808356020h,05e09dcd368c1a259h,022c0d45f0b48a434h,0eeec0e4ae9f413a9h
 dq 0de7b996cebe54f95h,033b63e7a3555e01dh,05a175088d3c59acdh,0b80226a91a1a1b0fh,0293563670809a678h,0cb7a96d671e60b3ch,0edee28b0d13f5e1ch,0e89d32b938b657eeh
 dq 0432ce4e79a1ae5f8h,0351f655d2f097cfeh,0cb1926bffd988f1fh,01ad03f7b1bee72f1h,0d0bd49d40fe38741h,0f5d5b5d3129ca4fbh,05698db348c8d08b5h,0c32d3424eec417dbh
 dq 0f041cc4497fb888eh,0e7dc1c6919498093h,0fca0d7f6db0b0620h,00924ba8eee192a70h,021f9cc9687cf1e7bh,0b3a9bfb0c7c08fdbh,00f2ff19a371a384eh,079a14b75249ef0e3h
 dq 0d9d5d086d3ee3f6fh,0e47b0998681e25aeh,04094c1fc1f64a09eh,0c5a940adfb1f886bh,0f19081ecaa1084c9h,064f8d95b6e51c486h,031990444099d230ah,06b81c9731cd75b8ch
 dq 0e7ade49b501a2f1ah,0326f21fc63ec4e95h,0eb164300e5300673h,0a21d9372f7dc0e39h,0edac54c4e0dfcd5fh,0aa8ff98e3a04fe8ah,07dbf487520a96320h,0f90902f84fffca10h
 dq 0b09f587dfd7b96d0h,0f99a79b944957447h,07db1edacf9e228d1h,00c4d60b6a5ef679ch,0220c40c2b62ab298h,0823636196772d1cch,02c35e5dbc7952221h,096e321d7f10946e9h
 dq 03c615452f5708f10h,0939157a7977b785ah,0172f9a150f46ac3ch,02540f8b4fc7c39b6h,0e1aa66af8431fb0dh,048c07ca5364e5345h,01e71721f99cc4d0ch,07f24b6eaa8111ebah
 dq 0f4ca04e85d1c38f7h,00f90b8420e46f965h,000583d6748d77f3bh,03e0c9fecaf163a52h,001c200cadae1cbc7h,0a308580ab000fffch,054369027d4ec7cbch,08697a940335d00ddh
 dq 0adebc2cf622b5f5ch,099a0f3aeb7dd0464h,0d45f97314b03596dh,035d17b82c7f13033h,067d1438a573e9de9h,0c125a5e25c245ec8h,08d49738827c3e2eeh,00edfa6a12f9c69dah
 dq 0690e2cd975f5a074h,02c764e0f2e7e1c8ah,032a68485f920ba86h,0cf8d789a09848ecdh,0caad294c59f67a94h,037e1257c89da5426h,0343cfd9356036695h,01ecf53272781974fh
 dq 0e474c508537bd5fah,08832894c034b0438h,0c9142a209573344ah,02e25ecd78f64f79dh,02cf7a8db9e245ac9h,0145ecb5e63e00812h,0d6bb529f43711c0dh,0fe13643363df5799h
 dq 03496a72d1eb483fch,048ad48df1f5a2126h,03862b9e2e1186916h,09c075022a00271d6h,02c42bfde1bb0484eh,090ea08791faeae3eh,0de201c2e8db06bfdh,0b48a92d4f9c59ed0h
 dq 012b10cdcc1d9fefdh,0a60d64f164aa901fh,09b43837982001e98h,0da86626ac38a298ah,0079eb00f00000000h,0440ba92925842c42h,03060e9afce3e033dh,039fb720a449468edh
 dq 06ba62dddec6c0972h,059f761fa0f550b8ch,0fa0855747c784fdbh,04905356519484f8bh,055d806eae660bb81h,0cdfb6e92725ef2c8h,08de3b8c666a9a1adh,0a6d95613c5e02631h
 dq 0766571f29d2590a4h,0dd5b6e6ef0e98d35h,058f45874c739cfa2h,080cbb33e84b4bb78h,0b0af5aa6d49462e5h,03451044e8aa5b2dbh,05093763b136db71dh,03b26421824521a77h
 dq 09701bd24b5a19d52h,0ab88e3d8b11db8b5h,09f375d14ac12d646h,007a0ac4894a52c0ch,0eb6690b1a29ef307h,0bd2e12a2d74290e2h,0016af413fbbb2065h,0a46e379749d12d9dh
 dq 0403c8735c7f822abh,0cdae65d045baa7eeh,0ee079f1b35348c5fh,05e18e788967308a9h,0f861b1fd95032cbdh,0bec0c634c4b53fd7h,0296d3a93d11f3e3eh,082a7834cbc9da2eeh
 dq 0b6148b87078c8cc3h,0b37d975f5c316ee5h,0ebf0cce868a5a397h,075d0ceeccd68e453h,0c24a63a0df8d277ah,08f24095be47f93fdh,07aa00596a3258876h,0d5da648daf1ff0aeh
 dq 0a72b9c296779c411h,09532291231d66a8ch,0d84d4bd7ac251afch,055a9dce19b33da78h,04da7e1dc4ecbb011h,05ae326c4f0c3703dh,06ca9005cd0e4c4abh,0374b9518f7c92d55h
 dq 07e6a9f98ba252d74h,08a49c2d3132e4b31h,0320857e5a8b62a63h,069093882b114759ah,02d7eed3f7e7fbb9ah,07ac6ae0e0620a785h,0d55d46f2794c2cc4h,0e843ae29e9e223e1h
 dq 0f2d86cd1e8501344h,07452003d83832bfch,036cd3bd7e0193351h,0bd9dfd1479048dcbh,0cd3c5ae2bc259eeah,04f1d24c4daf5de96h,0c01c528356080137h,071116fc9c9acbe62h
 dq 00c3efb504459ed3bh,09198d5d1aa813bb7h,0f814618b6274e29bh,01be4695cad6e1cf5h,0d0f3babbf0297a07h,075cfa7ef702ed6a7h,07a145190cc3de4e4h,096c620695b019359h
 dq 0cc42c95190334297h,07bdd125e0a542b89h,09bc27e19b04c38b2h,0562fdb242b7ecdb0h,03392825b619d250eh,045d4f0fe400e5e37h,0c3cf4ed17f6c89b7h,0056787f8fb3ba212h
 dq 0c17a68bfedec812ch,0bdc3f73e06885ee9h,0cfecf03a0a460ad1h,00e3525434ec552ffh,091803925ac5cd89ah,0a296e52ac8b47b6ah,0b49a4ac270d4a34dh,013feccf6266c0c7ah
 dq 0915fc19fdd0c8c1eh,03b6a237dcf3e7e51h,0dac9f361ac78efceh,044935ff977d47adch,0572c900b3a4032f2h,01227344589243666h,0b72fdd323c8cf256h,0f77ea297532a1453h
 dq 0da76aeb7b022ea15h,01db001dfdc179abdh,0f3a7e9a5717e3654h,05b7c65c1f7482a47h,00ae1554c146f1fa0h,0af255814ff1affe3h,02f34c3675baaa819h,0dddb96b4b106704ah
 dq 027ba6505174d16fah,0615e22feee6e6f07h,0b702d71ac635b3b2h,066df41b358d4df32h,02a0bb069e7b29e03h,0e7928650579771f5h,0d08d0f1fa34ea881h,057e517b49cd37e9bh
 dq 022c9cbb299fc1d51h,025917b3f10e4a429h,0ce0e21c72eee9164h,0975ddf778b7741c4h,096f012ed082637f8h,003edbab8d364a3eeh,0b346ac31016bfca0h,0b641e415360041a1h
 dq 0867ffb538729b682h,0ed6dc5100dc687f9h,02311b5739371808ah,00f40b241fbaf48adh,01883e262a46fb557h,03fa454b9d9125affh,0f3456f0c4fcd7321h,07b8d5a5720bf0bf7h
 dq 02c69689447e26f0bh,0b04530982fa5d4abh,066eb55acb215ea80h,0b61305c6a57a7dd0h,026cddb08f9d8141bh,0d467b7e918a40fe2h,0cbce19344a0fa9a5h,01ba4669f64b8448eh
 dq 0ab2deba560b661c1h,04065c01c6dd427ceh,036f864d2457e04d0h,03ab4aa3267f34a3ah,0bee8005d5a4315cch,0b4a7b37df99992cbh,079974fcc248646c6h,07073f6ab5b79748dh
 dq 0ee0fefde57266d38h,0b8f4b3d450de0306h,0f65a80204829932dh,02b0fdb61f937b523h,0af9ac608893e89eeh,05c57dcd6cf14b355h,0abc6c8c1a581d674h,0bd1e92c3d09fb7eeh
 dq 0cb655ac39182df7eh,05337cf1e567ecd60h,050e82391aae00959h,0ebde7bf3deba8fa3h,004ae0a03c57eef4fh,081f6687f3e4a6b69h,02e37b7c3f6f8b9f4h,006868c2ce7401302h
 dq 076de070c9e4025e2h,01785c63ae60d41ffh,01d5f4641e80981fah,0da52b87b7ce0c578h,005cad737b47fd464h,063355c63d0dbbf7dh,033cd128069a91d2ah,0ab920ed1cb3cc491h
 dq 0a32c284930e156b9h,0009f8d091b2d99bbh,000008c2b5640ac0ch,040c2af264a000000h,0e42868f93491481bh,063f19b1cf79c80fdh,0afca1d19c8351c06h,0c1644a95ffbe9dd7h
 dq 0eaab5f592b464227h,02193a2c37424bdf9h,0c78912a44962a125h,06089f2bc29ec6033h,0f9309de2d559e695h,0c757d235836ce4edh,0460dadd5b1f2b9f1h,0179b03ec31b565aah
 dq 0a0713a64dfc66426h,0b7516a10050b9463h,0c7caf103b7e60d57h,065c7d1d9ee7d55a9h,01b5349b405c1e4fch,097900ecd5b71345bh,0b5a63dd0291ebd49h,0815e5307d7b9f876h
 dq 0e22dda1c8c3b47cdh,00b02e42eb13b28aah,0b344f0fb061d5c77h,074e90be779611918h,05f3ad856624a0b47h,0bd92abe7527e3e54h,0a5ef010948621fdbh,03fa51af56aa6277eh
 dq 047efa0b936771705h,092f3eb06ecc99bbeh,06b92cf702065ecc8h,007727dfff4be3c4bh,081fce235abcd4c1eh,06da12c03095aaab9h,0e77be7d73dc1a58ch,08b1e6b2fe72511beh
 dq 0d382222fb475b2adh,0d9659f9d9182ac43h,0d76dc1111eeaf3eeh,0f999da21771cdb74h,01ffa2c37ee393c7fh,07d1728dddf968c03h,07e50fa556b866c9dh,068a7075eef31a816h
 dq 0024f07af98733afbh,0e3bb2583cb83abf8h,0b56cc6ac1f9ec274h,026dd6ba2ca7d16c6h,0e400e321c065507ah,0b75b154353187877h,0575f9cd278cab50bh,0a44c5d851b8e9526h
 dq 081e0e9a1db359136h,0a3b99c536a17170fh,0bbbc200f37940253h,0eead7d6b90b67318h,056e9648927c48ba3h,013a908c931369c34h,0ecd72fb2c1fc2e39h,05cf757cb78335272h
 dq 0bb4008562b9074cfh,0898fd3bccdc04ae1h,0959918064808bed2h,063539707da483cb8h,0111a09ec36fb7cb9h,0da59b4ec41d17083h,0f9f7466dc31d3775h,01d1c3cd1656be3b1h
 dq 0d4e530210d06614ah,07b83eb097f8a5fbdh,09e624fc1306421cah,0814898e90886fdd5h,0a4aa1d29775c2b23h,05c762d3598e89fe1h,05e206b83642cd2d3h,04919c68837646f8dh
 dq 0ca20e646ed1b2cabh,070e1a6a3e566f32eh,0edad63c9255d543ah,02f682eaf4cb355b4h,02168b70b9818d161h,0a02ccf30757fa219h,0eb89d2cef3ccdb94h,0233ec4c85a570596h
 dq 059878cde68523c1ah,0e103dba049cfe76fh,0aad18498fc0fbac1h,0806a4ca7b7c1832bh,0fa28c2e19c2f68d6h,006bb9657aef920bbh,0b012a2ba2045dc29h,079d69396cd27e7eah
 dq 07c1e3a8aaf4c794bh,0ee0abcb9a89cd245h,08b1e633313c80456h,049863523b06d30bah,06a051d6a9192917fh,00f7341d4be2b1b48h,0ae2497ffbe911f8dh,0e64bd6250ba8814ch
 dq 0b008ba5f5a66bcd3h,079e611d592943d82h,01770e565a895c035h,0423401f0c953b18ah,00503c1369fb1fb6fh,06c746d3b5560ac1fh,03140c11b16d9040fh,0d3cea04d132ebdafh
 dq 0103c32e8176203bfh,06bf604231a2d9091h,0b533662dd53e68e0h,088e51ecf1c3b430ch,073e731fbc11da426h,03445672d7b096f46h,0c56e53988761bef3h,0951da3a0c1035a93h
 dq 0362db89065a9429eh,0e85302bec6d3aeffh,0c7900f2c44c85d92h,0b5930c56c6e4b071h,08f674d6decdcf19ah,077c3469071719982h,07a947328fdd64a5eh,060bcb7c9a9e0f6d8h
 dq 0b4c1492ff8fbda2dh,0f4d28b2459b0dbabh,0a631616d5b7f18a2h,0a97c12e176ff7eb7h,0bf7acc613c59b0b2h,021988604775ed514h,0a695a4e32fe718bbh,0c2f3427543ff59e3h
 dq 06f5d6d2619979522h,0491906b6fb148dd0h,0eae8410bc7849ff3h,09a4fe6ca0fe87584h,0e6d9a184b77ba1abh,0f540c75a30598250h,041a28c51fc4ac678h,0da3c9dc6be0bc02dh
 dq 096c2705a496d99b3h,0158278b27d74ff6bh,03a153b13e1cb8ab1h,00d01e95937425ba4h,0c97071006ce1fe67h,00a6dace86797031bh,0d385d1103e9d5338h,06747b6b9bc06f873h
 dq 0a12aef3765e8669fh,06694e5b12356d857h,09da4e67c7fef8719h,0967f7e8f32bc29e9h,0ef0b984481a5c8adh,0f51c6191a5be08bch,09394312d735da0d5h,0eacd5705b1087662h
 dq 0f201b7831230348ah,08aad306342ee9b36h,04effd7f529cbb827h,0529b5ca1fd019f1fh,0d512168ed93a2d91h,0a0f2b92a0e587fe8h,0234e055689e89b18h,0d95e4b7ebbfb9e39h
 dq 01676ee129250a835h,0a0c03179e8c71b10h,05266671cd0dc1fa2h,05b8642c848f150f6h,0050000000000003ah,0a844ebf7ff4072e8h,0374583d48a95d84fh,014fab313bbb3dd46h
 dq 093a2849dcc11641ch,07922a6fcf9c7868eh,0e2e73d8411b61334h,0d06b9ae9fb9c8a7ah,07bb9695e5f74c87dh,0bae91efc75b91cd3h,0bb49179ae8d889a8h,03951dd5f4f61ce52h
 dq 0b7b83cd1d42e2f40h,0891a2d3216d0627bh,0924cfd51e8163139h,0ee467703a8bafcbbh,074324b10dc25707ah,0056273be1e5ff9b2h,0aaef0d80bdff9032h,036fd7a0c60976aa2h
 dq 0b2451fb54d960462h,059f82e4b6e9d6e33h,0490e78baacaa79efh,0a027f2e195559a95h,026463bd861238fc3h,01e44a1de5f7de119h,00212d0db6a97492ah,0a7dbcfeaba9e8297h
 dq 047840d6037bd68ffh,01ead1f865dd68f68h,0606b7964b8283f5ch,0dd2c2b63ccd23d2eh,0053370ad81b66641h,0d58835e4cdd582b5h,027cbb0ffbb5cb162h,0b518c29c6c6b7610h
 dq 0d4d576de81bd20f7h,06ebdcc3dc6037b8eh,0114c99c0e5a6fc5fh,0e2db04e6388fa1d9h,03c2ae0ebb577f3e1h,070af4b86db85eb6bh,0e042277b40a97e84h,09b0dd2b83075ef55h
 dq 05645051a69e38a7bh,0adf8a5b6c655923dh,03b258f6399b5aaaah,0f3a84ef611463151h,013eaa6c64baecd9eh,0a61580d2cf83c875h,0036229d56980140dh,018afd0fc70d7e433h
 dq 0e1ebd9b27b832ebah,05221b315df222739h,0c0edc5b7ef4af27ch,0c2d8f69699e2cbd4h,009acb90d657fbc09h,096cb6849b040ed52h,0a8e6f388e8746371h,0c173885d6297c697h
 dq 0d8cc79c4216d55feh,09ce973038b9ba8b1h,02e2d1538ec6227beh,09856ba12b6b9bf63h,064ebc806d5b6f80fh,0c1d0fdec7fa6b324h,09592534ef73e03bbh,02169c939ba890940h
 dq 07d304256822b51a8h,01481e1d4deff84bah,09a2e965ce791cee6h,0144d0a7bcefd198fh,06c0faf3520e7cb78h,08ba518a74b9e9274h,0bde3458c59c8536ch,0266ec636efee4460h
 dq 08c5409795ebe78e4h,0d6b10539b2797ef0h,076c753f6bcabbba5h,0e9595900a77f016dh,007b834b6ab6d9919h,0d9889215a64b87dfh,02ed26aa35cb4c9bah,01f02012b5f37c5c2h
 dq 01519e3a95be83895h,07b92010b801c0cb3h,0c5984843b0f0b81eh,04fa55de55b2419fbh,020b738b2550cf369h,0ffce6005eb202eeeh,07bf1e0397cd971ddh,08dafe06b32f412feh
 dq 0e0ba13a9ac009dadh,0e3011d698441ec8fh,06a1a9d2c66b15c25h,0ba7240ba6636cb8ah,0fe608ced100be5b6h,0c68c044d8515b608h,0793c4780c6ba3600h,0295a53cc9e6a0f7ah
 dq 0d72461901277cc4bh,0046f608b7e238229h,0e69521cc1634a8eah,0219feba4b9684e83h,0175722dc1c15c8edh,09f32670115b995f1h,054fc6a3dd0642877h,074c525779340710eh
 dq 0117962cf2551acc1h,0914ba8d031516626h,05ead3c13622a3bd7h,0a207928028d65eb3h,0bfa4e85fb7e9db61h,0ac8d5c1f049c864fh,0ad90162d0ee83162h,0ed75eaacbecbcd46h
 dq 0c9e680e48be0009ch,04d9e7d8c402ed42ch,01275299ee2d4b0b0h,0741a57144d714766h,0928215467e3af779h,0cfde2033dfacbb1ah,0ee154bf11a223dd8h,0005ca16d5aec2c25h
 dq 0a78472b9f61774efh,0d9e9c7a4d45c8552h,0dde8f9410ed2646dh,0578833afbd3d8039h,08060a6053bc2820fh,0287ba844c48c07e7h,0d88245e70576f1c4h,08224fb8ce471737ch
 dq 069fb974bd9eaaaddh,09224d10133d029e3h,0ded86328bec6ff31h,048035ff87550ef38h,0f6fa2514d2ab2071h,09ccfdc1c4d61fdd7h,0f273195ffff30abfh,04bbb0c7e59065abeh
 dq 06bdde7713604bdbch,039afab47e86c097fh,08c5d53c6ca5eefe4h,0edd563296af76efch,056c7995481483f4bh,0dd6f80c60bca3ee2h,094ee3814592d75abh,0d5545ca265290fa8h
 dq 0687e65add6fc25a5h,09eecb3f0f6d90dcbh,034a86548e24df82eh,09a9819e5890a7c16h,0bf30c901cabe8f64h,09d441da22f018405h,047f233ea3f55abe3h,02064f0d64fdd4b54h
 dq 06d284fe54bac5ecbh,0cc46c12dd97aab37h,05297c38b2b670d9fh,00000000000000000h,0ffba910000000000h,08601dc9031429c49h,061b2617a0e7feba8h,077bc0b4a186863d5h
 dq 046cc3a38d7412e12h,0de2670685875cd35h,0dbee7fa604cb0bd2h,0ab0e1190a1cc2b17h,01332b84c8cd1cf59h,04e59f611293c685eh,0402245c257acdf26h,0e881e29c78594453h
 dq 015ee46263c3b5e25h,010f01b7ba1ab209eh,0b5fd5da0538675b7h,0d1ae06bf7697d77bh,08100a2aa70f75328h,0cc103b7354dfc882h,053a8d61c3be565d7h,0dd7a0d4f7f423641h
 dq 09dd639e5dd3b8f4fh,0ca5dd73dc4257282h,0460770ee87f7ebbeh,007aa5acf606fefe8h,0ddf4c34ab37d7d24h,0be522a3387ce800bh,06e00c02d9ea3d577h,0d866e4c88a764670h
 dq 05fdf92c1b14bb1a2h,0addfeebad8f5fa8bh,0fee7a3a3028806a9h,005217c9e358edd1fh,06569130215d07e21h,0dbc5a3d13a988c22h,06d1246ded1e567cch,0a190eca03e0fbea8h
 dq 0986e85d763a6a432h,0d187236a127bef5eh,01d63750463a726a7h,033aee7c911d0a643h,02538f1e514d4d94dh,075ee4079322c155ch,008b17c80e69a6141h,06b6e7f7a921865d2h
 dq 0547d8a350ab45d2bh,0189dfc5febbed20bh,0f2d8c929cf06e0feh,08d7ad4691e37b3afh,0ae77b3e7f0683755h,048dbea26fe9b214eh,03ad3208fbdd23deah,0e7efbb837bfc00b8h
 dq 08134825a965e0dfbh,0ef166b3dc2f94d81h,0185b10d126d70d88h,0909dfd6fb86258bch,062f19777ca61bf81h,0329a4731a71a822dh,0c4a1fc7d4df04f02h,0620edb338ce69692h
 dq 010b4bbcd28617929h,0469cb8d5ca11e2f6h,0a997819d8f793245h,0e0884c6855486ae8h,08c115d77f66ae704h,0c17957ca83fc05d0h,02945d72d091a8d4eh,036ae13c6d2de2f44h
 dq 0ef6fdf1fd60fe552h,0a8cc8bf7e61c2554h,07cadc7c2d9445466h,0bda6030027b7e09dh,0d49519625427f719h,09cf014ac384e982fh,03f13514a6fcbc6d9h,089b29ec0f68722f1h
 dq 0da2a6edcf0a5ce03h,0687cff7f33ac62e0h,07d169c1440027f4eh,03c663e5a902cb12bh,0124642ddcee67f24h,011ca5f7673b18d0ah,04b7fffd30c7ed14ah,04629fbfda9e4f31fh
 dq 02e608ec7e4445ba0h,0326974e23e9e2e0dh,0d3b4f1c096af2abch,09f88f15e46cbfab1h,033b575ccae276890h,0afbcd71e928dd622h,07f96a9425945f255h,0c35986f14cbe023bh
 dq 0b6703089bd5dd459h,0d7dce49ce41e0721h,0bc323575fc66f090h,0d69939e4d7ce3c08h,0f183644f8dad8030h,09a416d0bbad6881fh,02f731f984e4469b5h,051061f2d7898c321h
 dq 06a694dc5239e7cf8h,0f634c766a5bd0842h,0caf14a649600b392h,0b921805003ba5d3eh,0c9e1613990f21ae0h,0c1f734c89e462d98h,06184a2ee6fdadfc1h,0f347adaa971b2fa5h
 dq 0d271bbe4e001b919h,0ae9597eaf733f67eh,0bfbb422fe2223ccbh,0055ff750eced3e42h,058d66882f80af262h,05550d1c4b4bded3bh,0400b7b7ccddea4dbh,0cbce6539205246d4h
 dq 0fcba983fb68d7e11h,03795ec724ae5fec9h,00c0eba49ed8a5ef6h,088c0d50e7293623fh,0d741c5fad988b5ffh,03a678ca1bc7da146h,09d31198f46a4d989h,088cda80274ec94d0h
 dq 0f0781e32f23f1294h,09079f01bc8f1e477h,0e6fff99c661c684dh,0ec79dc347686257bh,0e396a431ef3fd0b8h,02497b7fe23d828c3h,000000000000000a5h,017fa879100000000h
 dq 09c7061fec0027f23h,07780644bc43178c7h,0f2cd61d439f21092h,01391ec2a69cae223h,092c4309b13aeb482h,0ac2bd333825a8a16h,0f92c3dba4bdc0a52h,0d9dd0b6355b76b90h
 dq 0d44e5089ee25e179h,08189b036223b516ah,0c252295357920c8ah,0b0829d4da6a36d99h,00ccf9edc1fe0db44h,0dbfdcf08e0711460h,0bc3e05f13f9b32fbh,0a96cb4beeb00b15fh
 dq 05117893fceb8c632h,09a16ecd4215e8e2ch,0cf6781d586535e7dh,02ca9dc118ecc6f4eh,0c722f969aa71a475h,05e4e5e92ea449b57h,088ac4a9273a36236h,0b403c990a5a0b7b7h
 dq 0fe702bf87056d464h,0f84683d10b800ffch,076e891ed77ce14bah,0e043cd8705db35afh,09c35d86a4131d962h,0daad3b8a337cb2ffh,0d457ec5ee8f44db5h,011f87ace9446e76ah
 dq 050b61c66d8cb493dh,07d00ad9bb0788a33h,03f5c66f68ecb9f03h,0d96730e9ba56b6b9h,030971533ace1f352h,0b1ff6c92a4a57b7eh,0b1c1d032df569cc4h,007d078baf7740be1h
 dq 07d0d27c84389c914h,03d4cdcf9f9bd3e25h,040586c5459fa96a6h,0706aadff28be834eh,0ac365ab6e3b134abh,05dfc3d293ffb8272h,04ddae2d526996f2fh,0c1e0e9929d1e6368h
 dq 005eed914578647fbh,021a857d6404cc323h,03a4b6063ade0ab71h,04fd453ff940d8e0fh,08e539341b869da41h,0ba10121227fd2995h,030eb8753f441e3ech,0e1c6ebc0c5b43750h
 dq 042aebeb144a3f5feh,02f280bf55d6e3b8fh,0d3d34afed60b799ah,0f3d266a1dfd0f39ah,0bae9676573a21023h,04e7797bafa9f35f6h,01c405eb0842bab65h,09b714cbeb294192ah
 dq 0bdaf1b95340a9932h,0d9d89ea8be80308dh,0a21dfb38d8b0e519h,0b4c4be710a1ccab2h,054b3dcb9cc588d47h,084e735272a746db2h,0d4b6ac7dccccafe2h,0f07ab6396e0deb80h
 dq 078329a99f06832f1h,0c27d3278ad0f5d3bh,08834ef926f6804f2h,0cd33e4461b17c60ch,0cc7513e5893578b2h,0fc74181bec18c3c1h,05eeebce89f789053h,0bde99b764d125512h
 dq 003623658937ced24h,0cd22200243c04efeh,0d88459c6406ec534h,0f83cad70c605a02ah,06c4ed36a1b08a989h,0e9771a784f7579dbh,0de7a7e2d642ed9e9h,0c2257cbc1a98ccd9h
 dq 04ee80f058312e1feh,06ef51a75b30df944h,00717f10ddde111c1h,0e60226bd4e988733h,0d33fd615b7f48542h,0b1d7d86e36123ba2h,0d304c942758af40dh,09e076a7d1a6d9105h
 dq 08e0a5d80f7c30785h,098fefc0f4be6720eh,0f8e87388a01201bdh,0535f20934bd9d512h,062e83fefb6414d24h,0718ac0cec405459bh,06e77d217d8bfaa6ah,085a4920269138062h
 dq 0edae5d1c5aa0bf83h,014547e091c821e09h,0f31aa1ed687825a7h,0deb4c674f01a87abh,0dbf829bec9657216h,03198c20f895c217ch,08cf46fd544ae22aah,0c39c1b097420de8dh
 dq 0f117e8013b204465h,07b9623b74b2c5366h,04f74f8249d3991dfh,0eb36544bb0ac6feah,0362bfcf0a5b1d4c9h,0382a952fb4b3b324h,0eb2212ed1b1842ffh,030d1eb4f468bc17fh
 dq 0c49f4236f6f27317h,04b64a2e511a1271ah,0a62c0c1b07e222cch,091ebf85efc58b558h,0463deabf9f73640eh,047e709909c42ec6eh,0215481cf2339db45h,05b510f426032cab1h
 dq 0e118cf39e8f45bc4h,06dfe3782daf0c078h,0eeb5c7d2993d07dbh,07ee7f6e5ddcbc42eh,03857ca04d8bc5cb3h,06bb06ff232e5134eh,08a40cc398ecb6696h,0799f8b6d339ddaa6h
 dq 047fd9de5dbb76490h,0d864537fcc27e868h,0a1fa30ddbf845a73h,08da7acbe75484e5bh,04f79356c331bc5cch,099a2d7499fc7998fh,0f88df7d21567f6c8h,066dc146a04a95daeh
 dq 00000000000001e38h,0223b425060d38f06h,0b4aedc12bdb572a5h,0500aadc8ff700b4eh,0d411ba1a8e454ef7h,0d5fa3ebdd2704107h,01fbc7beef42910d4h,0141402d051e6ad04h
 dq 092f3d27bbced4cfdh,06e4884ba81900d71h,0df8cce5abbf27619h,09adc264fde607d30h,0b21553a16bbef7e0h,0adf999741e56b0ddh,0447227aa65da67e8h,036777dcd869ec13dh
 dq 0f6a27a8317c9481fh,0f88ebad2bf284650h,0f3dfcc864568c7f1h,0f3c84ce1b309ca51h,0ba298e044370f75ch,0f77253023752b166h,0584ad1ba16fea2fdh,08f7aa2c28d2b37c4h
 dq 0f976df04d2935439h,0e266ff816ef25723h,06c0ef3c00ff1e407h,0f70fb07c63226672h,03f99ed8495f3c8c1h,0a34c5b7c2f968789h,04adf8b5c2e31da36h,0921ab4438f949b36h
 dq 0909a0e2470ca96abh,09957c7928a5646e4h,07210d5c57e63b1a7h,032f99fce9262d232h,0165e1b9eb467f90fh,0313aac16822a4d09h,07d9354c3458365ach,09de33decacb25ba2h
 dq 088656477d5b3edc3h,0d64c451080871981h,00b944c000f11bd19h,052675e199b01f03ch,08affefcab1315825h,01e0586924e993867h,03ad5a89ec7231e94h,0350301eb7837952ah
 dq 031e2887b297b1b99h,0e5c06c6ef194454ch,07a2062a772d7fadeh,0be495b9b0d7af86dh,04590439062dc4e68h,0a9fbc7edf560707ch,0d11042a5c212a1c0h,02299ac24ecfcd8c1h
 dq 0cae71dd296af6947h,08ad689e5ab7c205fh,0dabb9970c4462029h,0518dbb3690a63129h,06f6c19f2e350ba25h,0b5f15024b33fea99h,0a381e7ebd56ddbc4h,032ce3eba17fdd240h
 dq 0bff86e9479dcf388h,0f9cce6f2af6288c9h,0b52805987efc66c7h,011d1b9d5d0e912b6h,057471ff957bb9a0eh,0dd281572f4329c40h,0b2cb5addab62b181h,04efd4c622982f8e8h
 dq 0d21960c181755ad1h,0b43a2e5c99dd7941h,0493fb38450ece017h,0d20a1c225a60b23dh,046797be48abeaa9eh,0063a6ada1438c8eah,0699e59268841ac59h,0f04f272b06d46df0h
 dq 0f183683c9f1a49c8h,0539051b5d935fd31h,08a066d99e88f53cbh,0153d39d5ce58b5fah,0c334192e8f89acaah,09d7a14181bff111fh,059769fc7049edb8fh,0adb1ad6525040ddah
 dq 025fd6f86d45fb712h,092e9ccc5b52dcf23h,064f0ca5eab4688beh,002cc16a13d14395dh,0ffa43fa24429dacbh,0f2303a7be08461dbh,0b6754d5d4eb9f8edh,0e27cfc096bf09f5ch
 dq 0082b874361c010ach,0ab341d7ea7e087d2h,0b049705ebfdbe13fh,06706dfc6b1cd00edh,073a0fe2fc90661edh,00f7d028e00d90edah,0a7287d59998d3811h,0a04ddbad739d6111h
 dq 01f5ffb7ae56ea2e8h,062c7067c3fbaaf09h,08ac72b8522835780h,08f14b1b01b7ec52ah,0504decd4291b0321h,01d80a7bdf1573a85h,02ce136699f40f649h,0212e260e1ccc827bh
 dq 0903dd2475c4b5e33h,0a49007d1866fe1f3h,0477496793c1f66f1h,0869c12bfa64c99a9h,060f7c8e3ad2ac306h,07e3b296e53e8c96bh,07b5a140f08557818h,079bb6c5a3111b7aeh
 dq 0c1afbd70f7ee842dh,01e98c4ba29783da4h,02397090d2dbb644ah,0d59266c5fcef2260h,0dbe3cb23d544e447h,0bc16d6062d84a032h,048e36b271f52e323h,04cc41173a7901bc9h
 dq 036c31612cbf6ab04h,099afb86cfcc1defeh,0ec8957dd392956cch,03f0e1e5a6248705dh,0f7444f5c8e232593h,0569bbbc843b72170h,0927a7068449e73a3h,0ee87a157438db250h
 dq 01218efec44a47356h,02d36bd621ea06931h,0dc7e2d88c6e3e3ach,03a4e7eb818a25378h,01e9f06fdb3065042h,0a3ccee30f61447e0h,065623e2124e5d942h,079b35176f8cb8e15h
 dq 099bb750a46090c2ah,032d74f6dbefda623h,0bc90e61f074166d5h,05190974234e94aebh,0c031ac4d61874592h,0285553c610787c37h,00e0e4af03c5cc3c6h,0e505366249184d9eh
 dq 08b18413e942c1f60h,0d7f877edbe4906b2h,05a371376c5b27b0bh,0f6b634a11f411072h,099ebe02a0c1a3e9bh,027feaedf147144d2h,0193c2c9d7ffc1259h,0d202a5f2247d0bf7h
 dq 0921eb94b7ed60e4bh,01527b943b7af4ab7h,01ff3d01acd3a1c0dh,0f4ab9f75d16967a9h,05f841e99e997f67bh,0c228060000007f83h,0d194f47b46d6a2fch,00e52762c6d09e823h
 dq 0060540175b3f4b3fh,059cb282128ff4574h,0be503b30e3718d37h,0ff736ed032127170h,0954cf87fae1dfc61h,07e3c6e75a5243b20h,07e84b5bab0ce2e53h,0ebc73d1285213b16h
 dq 022139ef747676121h,0b46c41ddb608678eh,0a7403f0acf3fcaach,0bbd77c342187a459h,0ecf672fc4717f053h,03a8152bc1da7d284h,0a220fa7183dd93e6h,084f8e84f13b71121h
 dq 0d6a3b208cc4ea21fh,0f5d9573285eb2852h,0c7597cb5c2b28b36h,08960fbe496996f00h,01824dbf2c7daa382h,0c3bd4a733b459b2fh,06cf10a15cd6c73d0h,0824aee8c22763374h
 dq 074839f382841cd3fh,04f1b6e39950ea126h,0f860b7908cb8ecf8h,06d97ed946fb7cdaah,04441a4d6a8406d0fh,0ace795c28cbb327fh,06388b141505eba73h,0508076f1984037e2h
 dq 0e1a769368a5acdeeh,0b4424ea0ba769108h,04033209fe80b3be6h,07f15e1566bae7984h,0088469cb0d03c545h,0ca0bec07228c3e7fh,0feaed7adf9afd7e3h,0120fed62ba926359h
 dq 0bb356862530311d2h,0aebf47e8f4e562feh,09e3dd2f4a218699ah,0be9c0028b5928bf9h,0dead889fc1e8faddh,03b30a3de4e12bc26h,02c6d65876045135eh,0adf9566c9742a62eh
 dq 0ac0b486dcfd283c5h,0d1fe1d4e447eefb2h,01815008150dee94bh,0f528ed51c0c5adf9h,091137d3cb4fcf750h,071b9b55841e6129ch,0ebc988524c7f2cfch,082ee035e67b62d63h
 dq 09b180b18340c0829h,02f8b7663888e655fh,0bbff3303636f2bc3h,0b879b29d7dd606aah,0b83c845f3d6463f2h,0038e51686666bc6dh,0758e919a32ceda6bh,0ae55cd09f27f4713h
 dq 0f886faeabf90a5c8h,03d7883c99c1d7936h,06adfc76f12b29a82h,0b0a2c5ac6514f2e8h,06db3debee00e7620h,029289d28bf4f9866h,03b322623bbdd514ah,02def9e913d5fcb9bh
 dq 011dc519611a66a39h,0ebeb4a10d925cdf2h,033985f43b6dcec3dh,0fb64885fe751e0a1h,0a093c04c0b5dc333h,08c505fb203eff2bdh,0a8bae60779dc2614h,0c637d80fde59d631h
 dq 07d053c7b8f16b599h,00e0a43b87646ebe9h,0db1236e22ce1f2feh,08d8f9e2f061fd003h,0fbec6433a8dfc6a8h,089c9076e799967adh,0df4864956162ac3dh,003bed0acb47b3093h
 dq 00dfedd0a1d0c6ebeh,00a8bdc86ee08975bh,0f6fa086db4eadb3eh,050579872cc44e72ah,05159448d7b40632bh,0ffbb3115657e667dh,07535eac940b7dc02h,0cfd500515ff18132h
 dq 0da67a921bd4a04b3h,065a55e7203506a60h,0b0b6ee27d9524417h,01304f42c43587826h,07f4b629abcd28755h,0297ef77a1e46b330h,03bbe602cffb5bd0eh,033ceb4960043bce3h
 dq 0cb2fb145f9c16f89h,06872a525139279dfh,06a0b8f07d194bdbah,07a2d7d3d09bebac0h,00640938a359e7acfh,0aa1cdef5f338f99dh,0608fe018c2e2dd06h,0488aa84014159384h
 dq 07a964de1e959246dh,050ceed4b57e72fc9h,03ce580a4e338a796h,0ad48bce52b56a59bh,016cd5e3496141462h,0ad786357cd363ee4h,0766e1f869766651ah,07fd1ae1687b4e7a9h
 dq 0dde974c34b7995b8h,0550f548b3d8b859bh,0d186ed36bcafe9aeh,047f87016fc197e4eh,04ed1f8114d0c180eh,0b477138e43e816cah,0c6343541eeea75b4h,03d39d83ea64d042ah
 dq 086471e2d3c19b854h,03fed808398c1c265h,0014ab29f1fa9b18fh,0d462e4921a119748h,01e3f6bf64b607a92h,04293e8fdb7023181h,00d1dbb6974721547h,060acaddfa2d991abh
 dq 02b417ca693324722h,0ef7d3262541729c2h,048af36de59a47184h,004665ef3904f2e1fh,0724be050deb54a96h,05a92152fae11dc33h,074fdd1a8dda0ee89h,0e63ee829ba997cf7h
 dq 0382e6a51fe0454e7h,0faff81c3b21900f9h,04cb1956500e812d8h,02e53e893b1407da1h,01402d38fe61511b2h,022f05a906273ebc2h,03afbf92c01a7844ah,0d3dd2581240230e3h
 dq 04920739ab4440b36h,04d8faac5cb173945h,0a446570bf02af0e8h,0cafa426e6bb2ab25h,0b30726a7b3875807h,0f602aa951df77cd5h,00099d531f42bf200h,00000000000000000h
 dq 05f9be8812b0e0000h,0ddac253b05adfe43h,000d9c7d44320b01dh,09a56d1f39e3b1f5ch,098c3ee38bd3eba86h,094bb2fa79189685ch,0279673c9010af989h,0f011b0086fc62232h
 dq 0dc2cf34473a7a947h,0cb35e3150601444dh,0f20d1da0d97ab908h,0641fc39a5d9615e6h,0c44097c444b86624h,0c7f8333378f9cfc8h,07cc281a8543c6261h,0af9ec65803f8e5ech
 dq 0f0abe55d1784760ah,008e7de761527a0aeh,0b71669f015091330h,05d6abe4cbf45f612h,0a4b41850884fcf8ah,02bd6facd03224693h,0549e34e25313e0b6h,022f0d4a600d80fdfh
 dq 068ff3068f495892ch,029820b46168b9b5fh,0cf361ddabf0c7f92h,0115f49df4c3fd49ch,07d07700eca382bc1h,0b7676339152a462fh,0fb10d2cfb883e8dfh,019f71e253138fc64h
 dq 0c8ef6ea4ed4133ceh,0665cd6751863f799h,0e4c2c5017f732a77h,09e18328c06cb5023h,0f8aa546ffda618d1h,0d2c80134baeec707h,09e3a261a5bf6fd36h,0060a36bb9049f25fh
 dq 02d3294ba232fe008h,007ff4f8c8b87f04eh,02bab491fe75b8dc5h,0f44bc06fbf3371b6h,032ab8f33f9515724h,0fd272f7b411fcb15h,02f00ff29ca94bc93h,04380226c9ffc5b64h
 dq 088e3cefc9fe07e87h,09a287089dd147cb3h,029531e4498db56cch,0aef6ca5a13463329h,05e160f2e9a1fcbc4h,058bd58d96fb3f63fh,0f433e04b7a57a72dh,0a6a2afb6190b2ee1h
 dq 00360e95f85b269dfh,00e0ee46737101a13h,0711461aa273d3d67h,0b3009f738ca50924h,06b52849481c96d57h,0cb8a6624f328aea8h,04b03f0d631812508h,0480225469a34f536h
 dq 08c17c7463acac866h,0287517e0d5cbc083h,08da1f62f2c34e7e0h,01a15d9b91f540dc5h,0a9d355acc6ac7b8fh,00dd87e3d2078cb33h,04942bc55fee36f81h,01d121ec6e64482c3h
 dq 02ceedf88db73fae0h,0f0825ceb0f0e2c95h,0300b1433526e133ah,04f11285d57661691h,099344d0093fd63d9h,081aaaf9af1925e67h,06a2f835413b2447eh,04a5cbd1fb9d2126fh
 dq 0cf48df76871215c4h,006d998e24828965fh,01cbfacde04ffd833h,0627ed76133517304h,0eeafd6c3a59e88f8h,062af11b221a727e8h,0abf936f3053a97ech,0b939ff606e251974h
 dq 0d05810c90e181921h,029430fda8f84add7h,065e266dbfdcfe22dh,0350bd42e2cabd4bdh,016feae6faed47c8eh,007cecfafde2ab22eh,0940ab953599daf75h,08ee95026c949b180h
 dq 030444d4bf1095056h,00b28d78b825c2c75h,0e0ad9d278bf1adb9h,072ded0705f9fcae5h,00ccd3059e1f8c3efh,0f7bedd969df5c6feh,00545a5da257dc988h,04d38b4d343d2b898h
 dq 0e20d70d01dbc9632h,055750d7cf13a9226h,00b661b4a97f9ce79h,0fb22cf023b77c31fh,0d26d0f5d542c1231h,065c825d031f423e3h,08ab3dec39e0937e3h,034b104837951bc8ah
 dq 079646e0027bbf296h,01b07a06ca6bdfa77h,0fad8d056f3b30a13h,0292dbbda5dad3ab5h,0a3eb7c9e8274bc47h,099c418460428c9b4h,0189d75009fa51fc1h,026d7263d692a2022h
 dq 0881dd117e96a258fh,01e87793b71e711d2h,0d5909da302a3d29eh,09957c2107eaa3305h,0b21bbe696d3d1862h,0ccd8586822855486h,03788ed531229727ch,09e87e41f6fdf265bh
 dq 08bda0fbc3cc61cf8h,0f632476a0e3db7c8h,000d5d38f5dc45dcah,00b284eb5ca51b191h,0111f3c6b20ddfa07h,0452c9c469d4e3cc6h,0fb5dba768e3f8dfbh,09876b4993a1209c1h
 dq 0c719583c49915032h,0e261061c55ae379fh,0b7644fa47e91db16h,0cb54cacafd222f46h,052c28ca8fcf883fch,006498951b15358f9h,09cf9d6850808a5edh,0c4a6de9f3bb88014h
 dq 00000384dd7e1811eh,00000000000000000h,0b3bd230300000000h,069a7215d2bce2f69h,0bf9e1fec45c46a65h,0221fcf564b034959h,0a98ee2c2bc97cacch,0e1615a0ee5cabbf4h
 dq 0a84c1442bc9fd0edh,040065d11c8ad2eddh,0f15eaa741e6fd29bh,06374df04c1915de6h,0e416f3543238a92ah,0586e9e2c9a623c4ch,04c12bf9ec91dc976h,0b4a08b954b1a91b1h
 dq 0bcbbecfcb2584feeh,041f5c31abb90fda0h,06f5b37869814c2f4h,02891f79680c80e0eh,0e2aee1033c06c47ah,058880e3bf25b22dah,08d2e2c4bdf9df5b5h,00ef797db03e5ce62h
 dq 075f15ed853cdd01ah,0d51ff53ca12b30edh,04afec8310c5bb5c5h,0fe4d8b1977ff2e90h,0b923ac5b907a1abbh,0271d8d1993340ff1h,0c96cc6954d4941a4h,04a9c0590de33f259h
 dq 0311c5584d8170606h,0422d3d53f4c3091bh,0011b0c8faf36cc94h,0e1140e5eeb65d745h,02bbde88f886497bfh,0067e5a73e12f3e0bh,0cb2a106e8e26ac77h,076ea41661ebf612dh
 dq 04fbb4f00ce810af9h,062ff521ad5e8812ch,0ef503181c8bea6b5h,005c6ba0e762c7e4ah,005a0a455b447c7bbh,0ecb5b1f91f8d488ah,058ca94d9d5be30d8h,0d33e6967bd623854h
 dq 0530c12ecc037e949h,0edb00891a86a60b9h,0ab4b8e11f022fba9h,04b46c17f9180ea7ch,002d546b5b7097f10h,0de5965f32f36bedfh,024ceb7becbb8433dh,0ea577ab3d9ccdd35h
 dq 0c5b1fe69f753d53ch,034a9c0799d7082d9h,0748a9d4439845d5dh,035028f7a5b320564h,0c0275de5d7b7f339h,031055fda76135621h,039ee67d5456cd4bah,0966e8b0534ef9988h
 dq 0f56de20312945286h,00f28546db4fa36bbh,0cab86494ad53a4b2h,0f35a64acc5c85923h,0159b9461a41d17f9h,03395af17f228565bh,013b927bd97a6fb4eh,0a6ba7908ce78a91bh
 dq 0d326b0595f4ce6c1h,0d2829325802f3654h,090bc183724001e9ah,0a79eb2077de34426h,0ee138a6adad9043bh,02bc1a011956f20cbh,030028524e86c4a8fh,04b45e52aa4e0a750h
 dq 02aa204b0734f3220h,004a66a2f37256f6ah,0acfad25a5360da5fh,0bf0ae948112decaeh,05e16798dfc0aa459h,06c221a53c9168dceh,02adf2307f832a6a7h,03ac777b59e0c8648h
 dq 0783e3eaf058bbdbch,0b4ed808a6b410ac6h,0ce0b421433a8675fh,0b2c8ea9d5de34f21h,0602f18ec2b96c065h,06ff0d0197cac0dc8h,0ec881a1a14b8061ah,0505f8cc18c987271h
 dq 04f762189ca784cfeh,0306b8f57a7564555h,065e92805e15edefeh,0c86281481f0306f6h,01de99b9524ba34d2h,0eba7e76c5248f1fah,0c4a692bf05b3e5d2h,0e55d1d34e28f1e38h
 dq 0653f3f00203e609bh,001021848bf5b0fe1h,0101fd4aead95282ah,088b317f57f153407h,0883164e758fe649dh,02684d576c79e643fh,0b77d75169445d2a6h,0565521d75d64f5c0h
 dq 03f305f6b0e29ba0dh,096c4f965d7292b40h,046df2516e2ba0d7dh,0df0013601a33969fh,033e1a8481be99f8ah,001ab0fed4f681e21h,0388d4c586240f74fh,07ddd7d6e301c1fbeh
 dq 014e22ffaac3334c8h,09408c2c4439dd0adh,06b584e03cc2dcb05h,0e8c4681d52b6d412h,0b806e48e3edc3646h,0a4005ff09fbc0823h,0ab6504b508f6e131h,0bc3b6caf047b6648h
 dq 00000c3309cb7bc74h,0d2aa5b8202000000h,081b00afb116ff79fh,03afc995c48d17a3dh,081a56d648c2608c3h,01446868b829e485ah,0f8a2101fe214c41ah,02b55bd094fcbac60h
 dq 034e18a3a267e79e3h,09edaaae6787dca86h,0699c65767475011bh,091bbf1a382d8b97ch,09f56c5c527a75b6fh,05a9a34713e2e5483h,062e2b7437d1d20afh,05e7c546cc8370572h
 dq 0fb3d8c7ce72df43ah,0babe7d3ca82184eeh,0268f1495ccf83bf4h,09b53f8c62fa6bffch,05bc946c451c58e22h,0d467a677c4b08d9fh,054e63ad13715c87fh,06c440293b8f0ba2eh
 dq 0fbb130f30151542bh,095f732f12329f334h,0ceb6c73d08b53ee1h,0ba8cdb017bc849e1h,03a73951f693477e7h,0a09a87b64e286933h,060a297ab49fe7985h,044c0fba1aa9d274ch
 dq 0c20797e881eb36a3h,038267ac97b890a4dh,0b005e31f399ff4a9h,01744babd0c47f226h,051a0b2fe8b8dbdd6h,0c4a201c15981c4e8h,01489a1c1c97df34eh,0e8e0ce1a62eb04d4h
 dq 002e631bf14eaee47h,0556b96f5c63dc328h,0d225b2877a01f428h,0a59729493dc845c5h,094e236f1fb321edch,05137b1ac001e80f2h,00b8736c90172da9ah,07484c4c4024f3052h
 dq 07f3c2322e4e30045h,0e101d0e2904a838bh,053bae084e57086bdh,02434e1e1a6cab64ah,05cfda98c6abd7933h,04032c6e9920ac974h,04c3b0a567f4d7e20h,0f1756f0405fde3b1h
 dq 00d2dbf2bc50b8700h,0af023f17b74b1eb3h,0c34cc128cba44b3fh,0afd0781f0e427777h,0f27e3b6701e81e22h,06a709c14ec0b6403h,02eca4c5d84c36c5eh,0579df1ee5425f52fh
 dq 053040130499dc9e9h,0750b875a50ccf1f5h,0724546e51613d3b2h,007d640f5ae52ff6fh,03a115b9ce6940943h,026422ca92afac129h,04470e0f098acfba1h,0adbcc58340fb2affh
 dq 064ab0db6ef0c6005h,0ab30509e74311615h,07866a99baed45ef7h,093ab3c55e05879adh,0a149f5c50a6e2100h,0ed2fd9e89fc5222ch,083b9400384d9238ch,0f406774b850afde4h
 dq 02cf6a8eb5caab924h,067f0621094312418h,0fb74abee8df7a9b7h,04ad892715d2177a6h,0fb0927cfe6436ca5h,0372968e0696e8075h,074a0e2327d4e76c2h,0f3ad0dc11957ea35h
 dq 00a3c327d2580974ah,07959ce5bd7dd3232h,08b3ba0ce78fcac59h,0d8b3531a560ae185h,077cce8afb5438ee1h,082e9f3e637bf9d55h,02c63738f20a944adh,0ed6f7544782ce4aah
 dq 0db9287ab73d09423h,0e30b8014604c6780h,010ac9981f723a7fdh,03ab5c009c71a6634h,074b7e083e2173b57h,0739d32f8031dad6eh,0336e40e59fd69e85h,0d11b84e21ce9179dh
 dq 07a27ef2e4437e710h,058d2f31a52d1b54ch,0caca53a5ee487f69h,0bfccdaf33a9900f3h,0de9f175b5b60c5bbh,0f689239d4ff3ec75h,057b1885ac6d20f32h,06598ed34d93ad785h
 dq 0c92fe796eaf478efh,097fa14d1138f9213h,0c844e6fbef320db4h,0e8324b43a70e02bbh,088a987b9d54fc72bh,0b9a1c649e5190edah,02864730b2c1fd3f4h,0b87576d79ef944f1h
 dq 00925fa39e31f771ch,0a7259e34926490d5h,0df1074e91665585ch,0143a7ed226d6b89ah,0f4bf5a45f3c57f61h,003d797ad3ea57efbh,01059231e9e9ffde5h,086c584ff98d35051h
 dq 029bcfd1e447d7552h,01f29ca79107f48ceh,02d95ecdd55031b0fh,0ccf03a216a63000ch,09f041c8f90473f80h,0624a1c8baa9314e1h,0035794e95ac33aa2h,0240fe298e2f0a9fch
 dq 0d14b071e79dac73eh,0d613f904d9ed8ac5h,0eb9ab130f8427c66h,09a347069cc835489h,02cfa9627dd4e6948h,0ec0d664223d9a767h,0a21396a58c436d73h,06f893f56cf210027h
 dq 0d09ce24156445f8bh,063fd3cbd0eff94c6h,0d03acb54b4ef63ach,020f20b55d10c600eh,038f619913988a0abh,0a714761dd08a5156h,041504a026129a980h,0cc5c897d0d83334ch
 dq 062adcba08d86f5c3h,0baafc4812cc1bdbfh,08035d34c9e5ccdcfh,0459e3297128c8abah,0ba0261a0f8ec6108h,0d378dbfcd837efe7h,0f26cd948afeb9d9ah,0569d6ab3e5e5eb72h
 dq 0d993976eaceab147h,091f9f668576ff7a9h,05675a893f1bb2699h,0fe049a8b16693d91h,05abc44d09edfcc35h,08c61f67e1d84c363h,0cd42d76910d35650h,00000000000003c87h
 dq 027928b6563e6e49bh,02f336c49dbe22f63h,09587e68d58ed7c95h,0327f83c6bf10185ah,0da26f7b0f883b9a1h,0c264a1ffa94fbd51h,04bcaabf8273d1a43h,093498e347785e396h
 dq 04a6e9f7c103f045eh,059976ad81cde7154h,0a0efec1312f7e208h,0673344435e60a325h,0f012abf375f13faeh,0b509c76bccab15f3h,04ddae8f18885751ah,0abfbd425d4d17611h
 dq 0df3b5bab6f9a6897h,0011c5ed435dc2ebbh,068e0fec3af39736fh,0fe370b87bff7681dh,0f0409dee11899957h,0012bdbe90bf460ech,0a02e30e6ad3ce317h,0fdd70ccca71ed25bh
 dq 0983a02a892fd726ch,05d8d1659f3893139h,0153be3524d7d2724h,0a0ac75fca6c8eb8bh,03c6aebe2ae6b6768h,0f4530e5b5b17e411h,03a80f16cfa45a131h,017c9f3a097fd9825h
 dq 0c14bd786e8bda3d1h,00a7cae2faac34a12h,0a786c5b860d12733h,011729ce3ee87fa52h,009256ba9ae609a99h,05da70ab2bb0fc751h,0c92389bc8702ac1ah,007229413a3202120h
 dq 08331d71ea6d7d441h,055d7ef14937cf349h,0d2094b5ab9a23a28h,056fb2b09fc9c570eh,000fd20312b684472h,0eacdbbdc7beb0773h,0c4df948feb3ae485h,065c2a2099003d157h
 dq 039542667529fc0c3h,05d796c069ce8f117h,06064e557cd58a207h,082503d344ab5c8b7h,001fb2e6111da176bh,044e790361602cac5h,09a9be0c13714943fh,03bfb00d6fbfd6fdch
 dq 052b5f54d5dd40232h,071544b562393623bh,05d7c83a2fc167ae9h,0a53e1cb7f6e7634bh,0cc0946caf55c1daah,0ce9eb549e312fd66h,0b36d1f2ff26c3f65h,0c9df3fd36fa7a0b7h
 dq 04a50ba2547cedcd3h,0feddd987b495e91dh,0c816181957d76972h,05e4ec3ecdbd791a6h,020735b8c1bad2789h,0ff1bc3daceac4fd8h,0ca083957415a064ah,09e35f7c1eb2c94e8h
 dq 09c3b2fd99644f33ah,0cd77a7146164a46eh,0300a9888b3aed1dfh,03092e3b61d5636fah,0fe999242923d07b6h,024dd41fb53264211h,098ea0880e225731fh,0c43e867b446641d8h
 dq 09a323d19fd6e0b5bh,05d0a378db7cc6821h,00a3cfbca0d3c6b9ch,038e460cf20e39327h,0472d1f235c229763h,09af3799fa65de97dh,048c2a24d249aca22h,05dbf172dd3711f8ch
 dq 06266763c7c17df31h,0f2b31105de5c392dh,0265c678c8387908eh,07765cad037ae628dh,0fe39c67c19afb5b2h,03606fa1cdc880a46h,09dde3238e1751a38h,01d30e516c6b26105h
 dq 0f3b0b1c2f5c7ac60h,0c7bb17b377471b5fh,0d7bca9ab245c9bd6h,01d5e67bbeccd7ea1h,04c8a2b1a1c4d5d74h,0f94ee4d7bdcbec29h,0eb7fe6bf5dca5554h,05b916dd4a4839048h
 dq 046cbe92ab33a8eb8h,0ddc7b2b0789702aeh,09b606ae7edbecd5fh,0c15d31b0b6c4c040h,0dd64cb2973a64528h,0bfba3f0482d40f90h,0320e48068fef9593h,0bdf6931882e8cc58h
 dq 0f790bc3229de19cah,0e0f9446daf54c6fch,0f9d601713afca887h,0d598344f40da2205h,017fc69a3f4eee24bh,027dc5a9fb15bd5beh,01b4da6602d0f5f4ch,0b1a632d6f660b4f2h
 dq 064725763617fcb6ch,0c74fffd9a2d7e4f3h,02183ba9768760256h,0ff9c392d939b9b06h,032d35a7099336ad2h,048cc344ce254de33h,03477f6381ac25de0h,04e448500b085244ah
 dq 06dace1ff8d448e6ah,014b7dee7c34c305eh,0f235b8653663d646h,01afc708281a3ae8dh,05bd6a87f0e8bb971h,0d42e9ada0149fca5h,03d99e6326eb0eda3h,03ad240a5ecf6c551h
 dq 0d69bc7ae73dd9dbbh,06f58e52e831c18fdh,0830922c27e6a8f85h,0875f6cccbf90b0cdh,067e65bdcfdefb455h,0f67b1fd1e5f52db2h,05d5c230eb4120450h,03d8a1edfa07560d1h
 dq 00e635e23f92b8415h,0598917b9f68b1b80h,0db97713ba579077fh,0f4f454b45d36804ah,02fd52a7ae76df87fh,0b861e5a98859f0b0h,0072f350400cb5c47h,02c3ae9e9a89fbe1dh
 dq 0788450193b7b09a6h,0236ec6b63c0a400ch,0e6cfd12cc0db74d4h,04615ee2b29432496h,07201dda47f1bf3b6h,0cf33796208bc13c6h,0b188f4737413bcf9h,0d9710a14d671d539h
 dq 06cc724183728fda9h,0d9bf886a918733cdh,0ca311cff0517c1f5h,0ffd10b3545718e05h,0cb04ddb171daefa7h,0a54a32472ffab8bdh,04fccefe6b8cdbdd7h,00fe52cace7ce5b9ah
 dq 06a785552906cdba0h,0c10312b877b4041ah,0d063fa4522b210eah,0653678e5e46a4998h,0d437f4d8aecfe455h,0000000000000f102h,02100000000000000h,0fd60a18d7a53a53eh
 dq 0d766ac4e2ff41d86h,0a85e674a94ba17b1h,0b752f1a69bc1ad03h,0dfcfd362d368a232h,057c19c5d868a3550h,0ebfec6b619847df2h,0d73dc0dd585e53dbh,067965fe6292f8ef5h
 dq 0def8ae3f74451369h,07f10008a26dec224h,0fee170dbe7e6b7eeh,03a862ef6ab56b6a5h,0800ce7fbf2e1eb55h,0750f2644527d278fh,00f1314a5a1830759h,09ad58bc54198f023h
 dq 0ce5473692496a142h,014340b5e1022a773h,016d91f7639d82d66h,09b352c4593932988h,02a4847bf2ef432bdh,042fdb6ea1537881dh,0cb0df17f352fbb67h,04731348140fda0a7h
 dq 087dff87c57cc49e0h,0309f49e468c41933h,0837ffce944174e50h,0602ce1283da4f7fch,09778f3f5443c6c97h,099ff5c2fda4e568dh,0affa7dc8d5459c24h,06564544bbc2c5cf0h
 dq 09a47fa8edd209fb9h,0efee423387111d76h,072cbc3559e38ae9ah,072e6af075725d052h,0ac0b43f957540dfeh,09748014392f5027ch,04093557b0a918751h,0c2f0042ba4a984c0h
 dq 075afa95b445ae848h,041e55ce60df2844fh,08fcc22c47520394bh,03360aa37ac83fe2dh,089f0479bdb4861d8h,018e5f26b6b73d028h,076647f0c1798a01eh,0cf38b16079fbd0e2h
 dq 0a3c0125f49f2ee83h,040c336cc65bbc272h,0dfb6377f6dfcc7f1h,018284d8009028606h,00c63913921dc4981h,045f29a61d73ee593h,02839f2a6647629a7h,0d3ce84dedcd38ac6h
 dq 044b94dccb13056fdh,068cb4e32181cb32ch,01ff47daf0eb48598h,04faae070cfe88c86h,0585a99fc5df0704bh,0d40fe3f597ef868bh,0ecc9a76ee0a89757h,0876f0479a32c896dh
 dq 033c2d8512dc58e4ah,0e2e922be54808594h,0f7e2c1d77a440042h,0c3a5061a1ffe8193h,0292fbb310b14b382h,0cc6ae7fa872dbcdch,0010d5dcf9992a92eh,059b59f750ea52807h
 dq 0f1fcc4396c86910ch,065125137b290812eh,0c5c02d7598d926b2h,05e566c23a9fe68a0h,06ea5ac83a9bb0b55h,03ce6e0ce99e43975h,0bf85c0ded7647c83h,0f55b8cac1caf45b7h
 dq 0ba5d4763dc378b63h,0daf19b91d723a351h,0aad091a37b564180h,0f2027fe1897438eeh,085af832b35a70f32h,0fd1993716552b8f5h,08c119097f6c52014h,017cd27ddbb962547h
 dq 0b3007168787062e4h,0cc1ee675c004a596h,025e65432c93cdebah,01e43c10bc0182e17h,04f61a4d1361615f8h,02626fe5f1adca9cah,096ced70b268ee224h,0423a74bb12dcdddfh
 dq 0af4317cfaeb7c532h,0101d162997db6679h,061ae7af00cb83367h,0a79bdd3ac45f9a83h,0ae395d86845a4639h,0e098fb7db0c891f0h,09f5b3941dc4bc1f2h,0c48c096bff224111h
 dq 092dbfa049c9c71ebh,03cd33e4cea9e508eh,09555f9822af455dah,0454975a15a99671bh,07db39efbb054fd44h,0d6c0b1f66db1a43ch,0d6f69e37a88b7122h,0119e58a6cf5f2ec6h
 dq 0fd9caf72c47e80bfh,090ee4ed0575c8223h,02d4431e96c49cf0dh,04d741e3b3117d47fh,02f45271664d31265h,09994d4ece994f639h,0f0d2b198272f50bdh,07d9054cc84c09636h
 dq 0ebd975d3f290d6f9h,038af75b2dff28630h,0610084368922a1e2h,06e2f7822b4105ba9h,0ed8fa94faa8ce9e5h,0db1770709a569276h,044debe50694e104eh,0eb378b628a547c5ch
 dq 044dfaa3ad149a88ch,0a6075294d7503cfbh,0c7f0276ad87660c0h,0dcdd25367afe1ea1h,0a628959e2bb9d7f4h,05bf5b6699b89efedh,08e72327cc9d182deh,045dfc41623c466cbh
 dq 079fb550ce0211ebbh,03942176881af78d2h,06bf595d8eb2de4a8h,0e806f0c20c40ba4fh,08224a5a13ab09977h,00000000000000012h,0438c5d0100000000h,081e6f7a9e780888bh
 dq 01f38760e445aa467h,0fa7dc6912640e732h,0d6fdfd1a85c6c820h,04abf50ef74b3cebch,0edc4643b40c53f62h,0aca5624d9158c043h,0090b94a00eb4a48eh,0317ef13302d95f09h
 dq 07a073c501c850313h,0b0f44b9435b0c9ech,0e89e4d1693695eddh,0391e1f69a7d1fa77h,0dce244887744fbceh,01c87f367464edc61h,0ca4ba1115557b4afh,0efaa2a0e15d8d920h
 dq 0566560693593b30dh,07fb77497234bb6adh,063d11b6f840f9127h,012074d33deeadf8ah,03e431dfd02542e82h,025c0234f08069267h,0516c825ef5c52ce0h,08dff106efdec89adh
 dq 0360b82b0b9b62412h,034d817dcebde01dfh,097468883b4b5c573h,070abd286e95666beh,09108757081e716e4h,0ee146a997a9238bfh,01e36ef58dec17865h,00659ddc4caee9774h
 dq 04d92157924bc071bh,0ac7a8d67a3cf158ch,0a2471e8d09787166h,0937c244a79eea2c2h,0509b2a7985a2d311h,0889c51e444b2b340h,037ceddd6e67770dah,05989b7520a89edbdh
 dq 07fc25cf72e8fccc4h,02a974b3c40a1afb0h,0284003c73ac7bcd5h,0f4523df006be233bh,0e871cba976c33e9ah,0a4679c39b1526435h,0cb303f834238281ah,070b5ee68a31757c3h
 dq 02cc5511e47cdb4c4h,0870dfeb2ffa959ach,0862af0ede3d4260ah,067646ec800e9474fh,0d7ac6987c1d672f6h,0db16195f0a74e8e5h,0b03b340ab187ec7eh,0b5b5b5e1fc74dee2h
 dq 0de747d666e21b76eh,044bc2cc4bfe68368h,0fa9d9889426289fdh,0edc717e09a53c247h,023275696f2b0ba79h,06d2aa00e53941639h,01c2c6ef7896d4581h,0e5563ceff40aa52ch
 dq 03c34decf60a3fdbbh,0653d6fe9e90f83a8h,0cb27d777c2b14a7fh,0e2b5d67e4006854dh,0ffcf2fdfefe1d272h,0fb5ab4ebd72b7adah,0ce63775b361f470bh,0641064e1e5715525h
 dq 037fcfd74d8897b8fh,0222d117dd1bdeb2eh,0185255605d2bf1c5h,0ac97513ede768beeh,00f690e66d060bd90h,09f94a069d7bb477bh,09071621d8c45f8b1h,06366ec96825b74cdh
 dq 0ab4e257f7d3acb26h,025a3970ce017ea1fh,0407bcc5519ebb5afh,09ffc385d4d8268fah,082a1d1b6d89a85b4h,02d9c2057d8bfc84fh,026c9d65c02164f5ch,0866631b42641a440h
 dq 09464734e9e4421bah,0fcf4c1fe9c903fb1h,082d87c8858ecd722h,0500b793cc64966f1h,00d97eaa49f43c21fh,01053d32fe7180b30h,04329165c405dd2abh,08469a81b9eb94731h
 dq 05b523a45b211bdb1h,02911df33d8c57fa9h,0ec5b292b86a2bad0h,0306509597aa1e9d4h,0ff080c5eaac7962eh,0b32f27f6d00110feh,092b18757fe31f9cfh,0afe9717fbc58f887h
 dq 07e8db53350ba28e5h,0b41ff9600ce18944h,09c5c2da6ea881e2fh,07ea55b003fd46db2h,00d5d3cef82a6d44eh,036ad17eb1ef9f1bbh,08c683182eadf7ee0h,032974757ad95a452h
 dq 022d37d78a8ad2741h,0492f0047a9a778e9h,02e6b0afcf2e5c70bh,0f544705d70e19b52h,0bb7bc32c893fcff4h,0a62becd7dbd71849h,0b4e7ebf81facd3ffh,0fce5dc762dcb51b8h
 dq 0584dd1856c518f8fh,0e1406622f0cdeb06h,0694f6c67d2323236h,0b48f3a0172831cd4h,0da29723e68f685d9h,032e6f4fd5939d215h,0d8a627acded9f39dh,0460a3a142d6cf424h
 dq 043588d800f7c43fch,0aaff3fcb50e06e92h,09145fd4d5fd07ccfh,0f40244df02150a58h,01d322810d06343eeh,00d38f6e7f79318dch,009f8c826af33c880h,01fa8ef90e7560553h
 dq 0061e92501db65882h,02c8c48d275a54f03h,099a42286d13d40a8h,0110212f3701c9bd5h,0251421937df81930h,086689c396c87e0bah,00e13d2e4cac22bf1h,08216f20e763f6c48h
 dq 00000000000000019h,0130916a33140117ch,09726e0c2c36630c8h,0fc89079c5ffb2909h,08da73ffab133407dh,04da01effddf59cc3h,0d8c8d2f5143e4f85h,03fc840aa097d7e97h
 dq 0e89ec89b0cc60edch,06a712c6a057b7872h,0108902a13b837038h,0534cf7173103a269h,028f3427991bd2818h,0a285856174f785a3h,047ad563139a9c210h,06cee5ffc4ec56b1eh
 dq 06a43425061af05e7h,08a498fea3ccb1ed0h,059d3c42265a04115h,03246cdfb4973d548h,0b963138b4654b837h,0bd63f69c17ac7b7fh,0e9aea9b8361afd5eh,0d4457d418857484dh
 dq 039d858aa83ae448ah,0614a23225f4d3335h,04234e2824eccc462h,082c8b5c3e5dced5dh,09a5307fd8add0f92h,01b2446984bbc3fc4h,08b77ac0bcefc0af7h,09feae18f7b1ac9e0h
 dq 04321d038d1dce43fh,0fe217011e28b53ddh,01fe4f4d21320fec5h,0d2707163179dade1h,0275f5d97436b83e4h,04562426f70a0379eh,076240b94e976a3e5h,03117a100ffa038cah
 dq 0ced751256794f5e0h,03b8aae7a1915e4c7h,032c6282af7867866h,0534e150c4c964988h,04a48848be95d1d7eh,00dffce633eafe094h,0dcdb5d553f9e833eh,02993f5e90d4be185h
 dq 0a47a412cf7258335h,080b71af09d475aa7h,04a8ad55a82a526b7h,0e13ae18cff39e60fh,04e2746adf9595a10h,0a72a6760d36e9365h,0cf7f23b5a6340c4ah,03912a51ff6b58ca7h
 dq 0b16c8709bd40d946h,0f6d7e37fc9cb9bfeh,0f272e534ec886940h,06211cfd9a0b52c82h,0cd1d9f2644106857h,0bee0f5b6cea5cdb2h,0c3f9f2dd37cd978ch,0461f65eb6a38af5dh
 dq 08120d7e35b1d9047h,010e209ef1cdc14a0h,02f4ec718390ee63eh,03022041785156a51h,096fbffe8c3716c91h,0ff4f512166b8de52h,0274de182e106f9f1h,09de90de148c1d8edh
 dq 00a99c40cdb9b8c1fh,04f753070a6a96423h,031c4d91bffbf3082h,033c50aaf1104b37fh,0324c061a1686f163h,02fb001b17b0572aah,050542744cd5e48ffh,0320753fa92d3c96fh
 dq 04825e82fd21b0db6h,0afb8b7a55208b11ah,0c3c64206f58370afh,0421fac1d7d09cbbeh,01b0a509ccd4cf040h,03b269f5b5619245ch,0e1d3ccf2a8c9a6c8h,0e0648ed4141feaa7h
 dq 0d00aa87a4d9c83a4h,0342d9fe9c59d5f08h,08c69d62d8968b23fh,0af1664b3920a0ae9h,026d104f865fd0d2dh,00d750e8a94f44526h,019b944c0a9ca3970h,07c44c19f901dfe5eh
 dq 00833464f7c39fa53h,059ffe717bf6a65a1h,0d710b608c32eec6eh,0c60745a87d3b65aah,08d4c2b78950fc63ch,0ef29effab48f668bh,092c240dc1cfee1c9h,0d1e7bffdd913b995h
 dq 00fd40abf56fea9bah,048bf05bfbe8bb885h,0d436133ce6633412h,0d0db1c8181729770h,062b75a1afeb9ab0bh,0de0fa028ef2b459fh,0b6aeebe05369851ah,0a84348b18b902b6ch
 dq 0e5b1e14f35bcf610h,01bcb8cc4d6835422h,0b035e2dc36b6a2bfh,0fc0b7470c05d0cc5h,0782438a89561e035h,05df3c1ac953c027ch,048a2089572e5dcdbh,05bea7a6e04a0993bh
 dq 01a09ea1c000ecb7dh,08c3b769a5532db4ch,056cdb1851df1321bh,0c40a193c8420ab37h,05ada6cc7258eab72h,0f9369ca06fbe5fe6h,01eb151b1c78f1b2ch,032c1a6f808e74ff8h
 dq 0134aed2d22c377ffh,04d225ff1c7f2025dh,0610db1986cf7543fh,028fbbdcf26af1b72h,08eecb76702a97f1dh,0dd21bc6c2de8d28fh,0fa6bb742ecba5450h,07fe35b096e226bd4h
 dq 0561fd1ddb68db547h,098a0401964ab8007h,0023b355d4a7f076ch,03edb128f59f3a6b1h,0e68d3c0b2bdda8ebh,04a7f3c106f7ad8f8h,0212ca04585b3d82bh,004ab7ea7b4e9098ah
 dq 046149cb2d64f3068h,06af7208175b6162bh,087959f2279240849h,08070721f21374d47h,09d6a1e35139e381ah,0a86db0335f08fb1fh,00a286e099bbd5b1bh,051a2bd866af0e138h
 dq 02d4664932befe9f6h,047c2bb2dcd7bbe4bh,076b3d65432e75bd7h,0a1ef1ec67eb74c33h,0ee098243a1ea2be8h,010e72a7e9d4c2cd7h,01b2902603cfae530h,01341f35c0f96a763h
 dq 0f8dc574d6be9ecf7h,0ad6e278f4be2b805h,0b9f956f23bd4011ch,0b1818c94bb262d16h,0413f5efc6304372bh,0fd3f4db34d8cc7beh,02c23261dcb22ee1dh,006d6527f07d468bdh
 dq 0164e4635ecdfd1beh,098a78b9d60fe8b39h,0b94a3945ebb0ae3dh,08567d50ae2329ad7h,050f16cbbc43ef2e6h,085d9115a4b68a7d0h,0ddbb053403c03232h,0bca73b9397f83d60h
 dq 0b5d0a645e6808912h,0fc1168c6bfc052f0h,0abbbf77281bbbe23h,0925c257c76741675h,0dfba1a0b132141ech,09e0d613f94d8c07ah,0b9780dd2b3dab608h,0da19c3150da2e0a4h
 dq 0cab0df32f23c2fa7h,0932cb39c5838b7b3h,0a787dc3a6fd16dcfh,09407d5f8e57fe502h,03ec4a7c480f59bdeh,04bd91bb638db3bedh,004848cd18373bd89h,0539d3617f68842fdh
 dq 096f5822ae13f6374h,0744e08a7419b390fh,0200ce855dd25dc9fh,0f4c85c080a1946bdh,0b080c37440e4d76dh,0752498d4420a6ac3h,0f01a4c1625fc0809h,0ae41eb641ca05991h
 dq 05fdf444dcaac8c79h,0eae34e72cce270a9h,07e093500000000cfh,0a823b7e29b053f75h,07d258efd46fd8a77h,047edc77ae338f7c5h,0428340ceb1e642b0h,0c10a40fcdeacf211h
 dq 05aa196487fa6f42dh,05a79dd48b506ef6fh,06e6268eacafa4445h,06944a3137421c703h,0da36fd215eba4cc4h,0b3d504e57e52055ch,0d6a8d075dec31f59h,0f1f8198656fe7590h
 dq 083c01afd38be4cd2h,0d5f1c01eab19bb78h,0a510479688861aa6h,02435c7edf8dfcbc9h,04b59181130341807h,0871592516e48f56ah,0ef3514656fcd048fh,0dfcafef9ff85559eh
 dq 073127195469a1a49h,006d50b9a9ffece4ah,02feddae7ca2b8c9fh,0e65f4524a3b38004h,0f94ae900e72a9833h,0c2e99d42db6e2761h,0d0008c7e1d83ecd8h,03d34fadd6d9eff96h
 dq 00a94c5c9cd402beah,0f221233ecf10dee3h,06f61882061fb0002h,0f823afeff77eba4eh,01d161ec42459c70eh,0d93ba340264f2165h,095cad2ced3a50aeah,0f1e2fe570453184fh
 dq 007e4d72da809a7aah,09d2ab3fbbb73994ah,0434b95f5b265e605h,05838c4f67d411bf3h,0887d52999bd0c04ch,06f5afe5fde084d87h,0a3826eb98c7cbe2eh,0b4aff38f63bd9953h
 dq 02782c7faf3cc2425h,05d59c6120baee52bh,06791b38339534cb4h,04b0225731d8a4255h,0fb827f0a8be89975h,014849a6062847854h,0bcab34dc9a80d3adh,09c048cba894da8dbh
 dq 06cddc966d45bd3ddh,01ac73794f3a01318h,0ee32cd9770e1efbah,06935a958bef71c6dh,0ff88ce1e052a1919h,0188bd955f369ea8bh,0e347130599e0787ah,0a5592fd9237a4c91h
 dq 060c11de9432fb6a7h,004ed0bb83cdeab90h,05774171f92a489c0h,0949115014df15a0ah,0dceae93514d0ff2fh,0162e8b2004be2fa2h,000952dc58d66dccdh,07a875e877e0c1813h
 dq 0fbb5d87c49ba54abh,005e43c05e9044905h,081270ad046698205h,02ccd0714eadbcf39h,0def6100314712a71h,0c8ec8f57b37c09fdh,0f4d667650112355fh,039f94aa6cee11af7h
 dq 0f88b10c67f2c2949h,09e4750f35e018a16h,0ad069dbfaa014e91h,0278626273022240bh,09a6a945f361c6eedh,059bcff76a74340e7h,0b52e6384947ca7b8h,067e47be670371eefh
 dq 0b0862471db507df5h,0603bdb82a05233d5h,0d71bb1816e0f6e3bh,0d54122d9a2273f39h,0acd1f4e10488076ch,00a0e6ecb70f0cf6ah,0df145a8bfd9d4917h,012e396876c2662f7h
 dq 07c2b778d08b8ce58h,06eef0630eec21b48h,09606af1629d05f8dh,00c78f22ece907061h,01e12cfa5441329a6h,0eb122212c811cdfbh,0f3886ea678b46147h,0385d4907b393ee6ah
 dq 076301a4ea66a2b18h,0ed97553358edb7bbh,019872e7655892401h,09bc0e135b6bbfac8h,004958d84fc68482dh,0b75b07084a982a6bh,06da5390f0ac0fc63h,01083cbfbc4467df1h
 dq 0ce47c86650bd37a1h,0f193a6448e7e2e10h,074e0f4363fa22f81h,027528a98d4b0b147h,01169417889f84603h,01c06c0651e064017h,038ed555047b62a1dh,0f82a745b0d298cddh
 dq 088d6c28f3a7c8fa7h,0b241b84a9f4a1a02h,0cc6b5469bb482325h,0b27b94b33cfcf036h,01b8ca0d5283f3811h,0eda16fe5635c9633h,0199f86d8c00f1895h,0030a666713168e6eh
 dq 0ef781b915176dc96h,0b6c1e1f674b381aah,07d7bd371b83dfa70h,0b2438eb87a2ddc4bh,02ecb92896c2c4e86h,0db02c78b003bd5b6h,0afafa3e2c1a3e550h,0e6180da51094702ch
 dq 000ae042cc7b18baeh,0b97581db062fb853h,0c6c09d35d90d06b0h,08767f973eee9546fh,0250d8eb40f9b116ch,08a21ed0c3999c97ch,008dddd39371f0acah,0d9658f51e9f492e8h
 dq 0eb27659d01f86759h,03198f2fed4239ff4h,078c90b1116d09cabh,0ffe220c8beda06a4h,07bbf29c70bcb93bch,0d9730b20618dd2bbh,0104437f067ed9ab4h,09d2f28d153ea5a29h
 dq 0338c7384419b03e4h,09eb81a201b4bc247h,07d82968b7bda64bfh,08ef2fabf6b8316b9h,05aaa15d7d9bea2d7h,0cb4a9c1c7cceadcbh,051d3c4f28cd32a57h,0bea5e607750ffca6h
 dq 07216843cac08e216h,0167369e26ca6bb4bh,09702ae5cae19d78eh,08561765783a6cf0ch,0b8f8baf2aaf34689h,00a9d509c94f44038h,07ef08bdd5da600cch,004a40d067b6e30cbh
 dq 060974be254881418h,05878e17cebfc783ah,095a7110b22fc8bech,02b553684677cdb8ch,0a27f9d51c7925f04h,067d3dd5223d42d55h,0d4e13b09eb8d4093h,01a745568dc204769h
 dq 0a8e4b109eba71f90h,0a514859b52dac9ech,08591a395cad23e8eh,0da12958b5149b191h,046407123e4d35bb6h,0f9505c47a4fa5aech,029d2b25e9f1b46fdh,09ba1d177ad79eddfh
 dq 05e012059ef73fbe8h,07081f9095b5d9650h,023fefb4ee4c384c1h,0cce78544d805e427h,0cd4c76531902475ch,067ed3166e5da3bf6h,0772e4e8136cb2a65h,047ad141fb9b6fa9ah
 dq 0d9952a2a139a988ah,0a89bfad60e37ef99h,04c3275185707493dh,07b92496ee3a0de84h,0204bc9f04d7afc6bh,0ee9a0ab80783923eh,0f4a0a8f6ff3a3c33h,01347ed20b41550dah
 dq 0cb4c3bf806afb5e1h,0c8909c2f820f4370h,0b408eb0e8361d43bh,05a048053343d1d93h,0a13f9330272dcd21h,0471210e5e80020f9h,0d1a96c7b174dc59bh,075476373a49a1523h
 dq 0f699ff974e29ea1fh,0658df979b87f01c3h,082c1477eabf2480ch,0edb5eb85f2745901h,0ab7f4d04a1a4f648h,0d84460bd783e7525h,0ded9dd7e163ac400h,00000000000005505h
 dq 013ab187a116ce507h,0ee6001b5bedb8983h,0d460d64c6cc3de9dh,0e63516a71ce33752h,0c71db7ce1506088ah,09e0b63f9619df803h,0375f0fdc217a97e6h,0f401852b16d9faedh
 dq 020be515038e11062h,0b1a4c0fab7f58790h,06111e718de17ed65h,096eeb4fe83018c9eh,07715ad001266d899h,0bbe34d51f326b27bh,07132e990db695ebch,0c0e8ad115b41a580h
 dq 09fbaceaeefea561dh,0acc80f4f2daa865fh,030015e3daa4f41ddh,034af46c7f4252b11h,023c3a0f825918a4fh,03300512aaf5c3fc5h,0a32b397a2fbf9194h,0852bde53ac3cf327h
 dq 03275099a799def48h,01cd7e67e32831e5bh,015c9fa999b0214e6h,05231f39434494106h,0c543529bde9108d9h,0577aad096f735386h,00e4f1bfe96d6ada1h,04fdfd6a50c9d963eh
 dq 082bb83c80d36e7d7h,0fbc2061038b45876h,04458773b0aa153a6h,08b59a19e82cb54b1h,0f26278cbafa3cf9ch,03f49168f7c6fd65ch,0088febbf067891d6h,02f205631a3d44759h
 dq 0ac194162d7a64127h,049a7779d9dd7c3d1h,0ac88b5515c4eda55h,0e1f57eeb4ac1a27fh,079f31f3f791e5b1dh,0b6902e3935e83c15h,08ee0add2d501669ch,012d86c3cd5cc09e1h
 dq 0eb199ddbab1585fdh,050f9f3f3a923c9b0h,0dce8d072b91ed414h,0e8ac3a811582e701h,0fd540e5a1429ec9eh,0d0031d17d33e6d89h,09825cd57813fdf08h,000dec239cf079332h
 dq 09ccc5a24ec880fa4h,0f5e6926d180053a6h,0a7f43580c35ff48ah,0b975e43d2c441495h,0a9c02f758c891864h,04f2342fe54edf699h,06b1b440c8af78cd4h,0a41c391454e55dddh
 dq 0f4c47f3d9b724109h,08f103836006f6a7ah,0d628489f7c851acbh,042762027be3be8ach,00a1a6a71c74d09beh,03dd468f396a1f01fh,003df24048a809a7ch,0e01a50125d05495dh
 dq 02d4616754c1c3c69h,0531153d90a169b02h,055021611c2e3b8dah,0f3d16632a4b0cce4h,0e3a6d710f9662c15h,082df1ee96f8a1b43h,02b37e6985e10b0f4h,022f36f2652e4a86ch
 dq 0ba75d4a555c62379h,06c50b07e14ed4bd9h,06c613970169ee572h,0cadcc4a7d58a2d2dh,0451a2fd24e95b85eh,08de8aa3f48188e53h,00165eae2fba81bafh,046542421c619d1e7h
 dq 096b23aef967b19cch,025328c9d3b54df03h,0697d7aa8cd538f8dh,0fd9b8c91fb7b2f6eh,0c018f669594eb855h,0da6b1063d2fbf844h,034d577f086b3c341h,09c3ba12bf396db0ch
 dq 018e1eb31c1c9f302h,0ce1c9dd4c046ab07h,0d420d4318363e1f1h,06f8236b429eba4a0h,09ad28e7387428070h,0aed780f9029b5e08h,07ef574364f448e4fh,0742b7d17f90418a6h
 dq 05e929f4800522138h,035d1621730de5df0h,009e5b2c49ab18460h,0b2b4e8b7ca254672h,0cce99258d7b12dd8h,0bfb69d35a62b13f4h,040b19ac0ffb55581h,0f4ab9a2777afd601h
 dq 02a4beddc3c493213h,0d9a84d823985928bh,0fee3eeca609ea780h,0f25319c36648b604h,087ece9c7b13e7d68h,067ad512fd49dda9eh,0159f016776963dbfh,058a95e1ca064bde5h
 dq 057de5278a30ba710h,0357f7336acfbcb77h,007d8500db79099cah,02a0450f73e76befch,0dabad7a22462a0edh,0cd5b2dd013ed552dh,0162a8d381fb7ace6h,0b285155a6d22bc91h
 dq 02d9dd12b1ecd02f5h,08c2849df611b0449h,00ae9cf641bb750d6h,0c97639035acafdfbh,09434dec40713d294h,059303cf3ba1fab59h,07b9842721b2ebc6ah,00863cef8446be0a3h
 dq 065e649b2ae1c9aadh,0216f10e8c525598fh,0e76aa371da57a17ch,0af19765b7ff64753h,06039d3d6c5cfc518h,040d7587d896b65e5h,0658eeca3e8fdb191h,07428babd897f62deh
 dq 0e013bbe507dd1382h,072485eeb390232b2h,0b6404a007d09aaa3h,0048215c1a9a71ac5h,0a7a14b4c60fd0df4h,0b0d1896080551a3dh,062d7fc61199e4fd6h,08dbbaa5559fd2bb1h
 dq 0f348f2358e4bf5f0h,0c015782e205c489ah,0a59bbf38b3b8af67h,09b83e85e1ad4a0e6h,038c4adf7ce9c3e8ah,063d5a8fae9cb2308h,0eac1866b555c3260h,07b6aaf0704777e71h
 dq 05fb7978565725c7bh,0adefee3ccc6475f0h,0d36bb75e143a0cb2h,0ca3360cdb4c26f8bh,0e546270eb2002aeeh,0f1ac75c5ab5177ebh,014eb3993011bc0e7h,06d14f14b12c70928h
 dq 0131f2b2cbd81451fh,03ee9c480099898a9h,0f9bafb77e8ee20c2h,02e977b67297556b4h,0824bf28a035c4b2ch,09e4e5f9967f4f931h,007e3c21853f1c2bfh,06e7f5cfdb3e095d5h
 dq 0fde8ffc3c80f4ff2h,0d1f094769cbc36feh,0bec7927c0ade3f60h,0af64ad450319950eh,024538ad6a0867c23h,000b25caee7b92637h,0dad97cff1eeac81fh,019955d9ebafa6863h
 dq 048feb5affc5e9f91h,0aabcfe9a368edc8ah,046e0f13c62829120h,079f34ae418d50a65h,040d57abc2f2df266h,07c5b6788a09643bdh,03563625ba5af2391h,0dcb0dbcccf076748h
 dq 072cfe0ce06f7a4d3h,076454c54651e84d4h,08dac1f714c867b56h,0db290d2b35149836h,0daf6aaa3c48520f2h,09821d2a9293944dah,0523b9eb63aa53a19h,05a6ed89df251a39eh
 dq 04f3dc83d5ebf3892h,050dba737bc6eed7ch,09a0def24727dd385h,0acee3b24c000051dh,041a452c77a93b893h,0cf13128da2aeef06h,0705aec135b0eed3dh,035cfb28df51bd0f7h
 dq 0d791d5640bf491edh,061f9184ef71754c0h,02ae2a9c0f30953b3h,00154196e7ddca813h,0e160b262ae518c22h,017aaca3e17e66542h,0d62e927a765ca295h,08a2899ae2c5b3eb9h
 dq 0fce64f7b0560e085h,08229bcb6e0dd81e7h,080be126c84ebf7c0h,00ad2dbb5a3d519d3h,0939e3c296dd1a2f1h,05c9650ac3c6371ceh,00110cb24dfd4528ch,02b70b7097f2dcbcch
 dq 07e4c2b0114c40b0fh,0508de7cfa38cabfeh,069a7368263bae893h,0905231eabe32e902h,06554006bf6662766h,0f1e5a1ae971da2c5h,01137032f8fcab02bh,02b01fc11341cfb25h
 dq 0f85a3a93c97a2e4dh,005b980ad6c329682h,08585f2177295848bh,004f322664c1594a4h,0cda0df817c7bcafeh,0cc9fa121b17d598dh,000000000000000d3h,0f700000000000000h
 dq 01170b655643d0b87h,02f749a3b674707dch,0ded2191b11912b68h,07aa4b585618265a7h,0c28caf7ad4460084h,0e703251c0c95a1a1h,096a89160d4d4da69h,0345d5e6d601cf353h
 dq 0c90692c6acabeb9fh,01fc259ac92ffc74ah,05241f5d640631564h,0566b2ae7cd9f7ab8h,0c6b755eb6411de26h,0a5b32221ab4fc979h,016d6ce8ce02a1f2fh,0f69a6661de1eee6bh
 dq 01a1d7e38703f7f85h,06065dbd0a4c875f8h,020142682e006ec48h,0fd9e85bb31186f59h,05273d769b545d664h,07415fca4e7d6950ch,023b961831b902242h,01d02ac80ffb168a2h
 dq 078bb0ad938da9902h,016e52c4842d29d4bh,0bc7db0d1685736a9h,0d27c868457faa88fh,07f5a89142d7109d5h,01c1a876c5f92f278h,059b68446da01b72ah,0d64a2d072e327d99h
 dq 0d996b24ae0b44aech,080a7fae4988dcb4fh,00515fc7ed63bf8e5h,0f635217abb034d04h,092bd5ce677fc60c2h,0809f53f27a8c6255h,0b3506b43b843616eh,099cd18d9688831f4h
 dq 0ad741d27af6fcedfh,0c980538a1809acdfh,0310ef4a58fea042bh,06f218e46760054e0h,08f4749af931b3e7ch,06090eeba9f9b17eeh,063e2f3c4b642dfb8h,01814c30e8576276fh
 dq 0c588d642a42d150eh,077bd89d652218347h,07619785536457d7fh,04f24786ad7882f3fh,0b0f92a340e2da52eh,045a6500e493a7f3dh,0ec4218e57867d982h,0f33781b158c0f3b8h
 dq 021bcd22209fab8d3h,0d42d36366487cfc3h,066ad58fe5080480fh,0de4e9436b6b79d2fh,012b1f6cbd63059a9h,0bfedfba72cab922ch,09941ed674a52f001h,049c7e3321932168ch
 dq 07a61c72ba0fc3769h,03b626ba3897ef423h,038baed06f094b595h,0f8f9aafc298cee1ah,04dd97fc33d8d0efdh,0e8179b673c2b0878h,05340c2cb9bb942a3h,0ae66258900a3a529h
 dq 071ba3bc50304ae0bh,039f00acdee4cf8beh,0a172b6d81735fe0ch,08c6cd464670b10b2h,02d3068516ec62802h,046ff876d0e1ff2aah,052839bf93362cedbh,054d5bef6863e272dh
 dq 0cf57e0275b50368dh,0d5acd37f9dcea24ah,0d2f12bccb80088fah,05f8a7c1635630894h,0befba683e5e4a808h,0da1fa505dbe438beh,02b685db943caef19h,0b31465ec2d6bbac8h
 dq 002bbfa5b61908d89h,0fbf37357b084a286h,07c468155eaa6c416h,00b55d91b379b6556h,05637a0fbd6f1743ch,05828ccaf3d953433h,0e7666523695977b1h,08d50d727a2668bb6h
 dq 008acb4a673ba5effh,00952d328c17b6ddeh,0d94056fef5283541h,0842167dad73e6902h,0751fbc3ee2617e55h,05bca06729f83a7c0h,0b7daed072faf28a2h,00d6e91c04729c40fh
 dq 05e384d0ea97dfe2bh,09060407a13411815h,07714a409ed6947fdh,03a8f198346a1b8bdh,0e1abc96ae04b484eh,09b7bec3d6331dd92h,017ab7167ae98a621h,0fdd5c84da2e2890dh
 dq 0d62a2f13630135bch,0308455419bbc33e2h,081664d1cd4fa91bbh,0c8759e6971e4fee4h,0f90e207fab090effh,0861462f435254012h,0a4bd770358e7fdc4h,09e87e9332798d4d4h
 dq 0284c617f634e5396h,0c36b974eee6c7151h,0a47e0f1882d2fc2dh,07341fb907fd12f26h,018913d417e52dbcdh,0bd117c4aca0b6225h,03a09633925ef692ah,038c5a61eca63725ch
 dq 0bf19296bf3b6ea9fh,0e65da6b162eee048h,08455d957553d0b2ah,0739797a80a217827h,0921910ce8523b788h,01297f779ced1319fh,0c8f402018ba823e1h,09c77373233e5c618h
 dq 09647ab8a869eae00h,03ae41dd0dc377e45h,0ceb772ecda0c5e99h,0ca6a29be999c8e01h,098297242d2acadd4h,0fad10a9bc3dde1cch,0e6c2be1ee9ae1c98h,08bf215db5a1c1278h
 dq 05960f9d15acb19bdh,045fcd45fb54f1d1fh,03ae0b35a4d6c59efh,0b84cd429395ba3b6h,039e16b29a33a5d98h,07bc3029176b7a2dch,0adc84fc102138132h,01f87b5855feec167h
 dq 0445ac5779641ed5eh,0c338b1b996e50185h,02723deb215e98987h,02f68c5a4fc9188d1h,0eb399ceeaebfc3edh,0c8cf2721f860cbabh,0962336c910fcb26eh,07b36bb4058acfdc8h
 dq 0c6115b8d106fda33h,03347ca785c007142h,04b74ecfccc97856eh,07b2613127ad29e6dh,0f8eab619df5cbd6dh,071cd18092903d908h,0e0bbe997cffad2a2h,0c7f7368dd9ad362eh
 dq 003454dc87257056dh,0e1b3c45b1c06ec8dh,083e4dd3b3d9ecbceh,098dfb5e2271bf630h,054ad5c98770a47c6h,047184ba2f87c7a39h,036709a1d5ebf8efdh,022029dfebe966675h
 dq 00f49041a9a0e3ab4h,03ace34f5c83d75aeh,0fbbea59973535c00h,04a1271d7f4c3393fh,00d8afbd089972e65h,0006caf4f7e901271h,0ca6a307f6a6c06bdh,00ae73b3e3e1676d9h
 dq 05e21ead9b26ccf21h,05adf927b328885a7h,0d666b4b5f9987be6h,07994b97eae3d2494h,00bf59e09c45dd00dh,0c50869835fa75c9ch,0d70295512e443b2eh,02ffab7a2fce660ebh
 dq 072fa472c5526904ah,07a5eff6ba9c6cbb4h,005da55c636471665h,0674440367fb14d0bh,0b9347ef33d58221bh,06cbeb4e254fb464eh,07b9eb9bc1bc23d72h,080978c0b66cfc2a6h
 dq 00000a922061d6e39h,00000000000000000h,0c704557dfd2b1201h,0ecc6faf4c11c861ah,0a18656b816784303h,0aeddf37c95cc20c5h,0660ea63061618b83h,0972f410c826676d2h
 dq 0e6026984b20cd78ah,0a09d1d3ef73eb475h,07a2b35b4f24e96e2h,00f70e44cda6c2cceh,0575a14acd2ce91afh,0b65f6070837f2cb3h,0cd30abf843116f08h,077f78eaf03aae062h
 dq 0b464eb68c7de1a3fh,0dd173c6a24597a9eh,078ea4e339b6186feh,0b5b01748faab355ah,02b98c3b4455c8d96h,08d484873b07ef159h,0c651b504ec948513h,099783830b65ebb95h
 dq 05ad9a2f2f071d03eh,089f0fba69f299661h,097fd41d5eaf5a6b6h,0972874965b3556d3h,0c5019469815ccc00h,0421367b79fa44b8bh,0611ee571c833f347h,08bcbf30adf0dd88eh
 dq 0b3d23dc182292898h,0b5929602d4f1a4b5h,0f6c49b3766500793h,0236e5b0b99e63df2h,0c83d220c7adef0c4h,08650b94c71476c15h,03acb1e008c5f2e19h,0f73636f11cf8db56h
 dq 06652dcd83dfddf5bh,06d571478667e5599h,0298608a37fdb72a7h,044ca02dbd7590cfch,06178153b61837e3fh,09827ec228b622fach,00b46760ddbdaf897h,051cb44a67c0ab8b1h
 dq 064044424c95c7e31h,0d4bfb4494eabd60bh,074499e1cabec2c02h,0f3dfaeddeedabf4ah,03d8072bba93d3d3fh,0f110bfa42935504ch,0c3081b43bb9adab1h,0ad123b76156d3093h
 dq 08cf08ef69ec04e06h,0db9aae25bac385e2h,097a5323195f5d737h,0bbbaa5cd7e6bb2a7h,0593a6e70d411b4eah,05fb784b253ff0b57h,00af764bf5d655294h,067c61dca87d2d64ah
 dq 00344df5c69a06678h,0d278b8d3c9dfde0ah,03807dbffa31bec95h,032965206d264261bh,06112f3819ac2b50bh,0959ff7912ecde5b5h,04c511a26c795ddb5h,025fed5ad02707302h
 dq 00ea63e37cd8e1958h,00c01ef7cf13289bbh,0b649fa6365b387e6h,09184e9e7f230b943h,03d3df96b80a1b4c9h,06833b115eec9c677h,0f00dab2fe31d452eh,06711d89c948dc4f2h
 dq 03980873d5ca82ec8h,0e2c8baa8033abfd0h,0dd778fed47ec5a2dh,0efe947fdf0f5842eh,02c3601c8a093f915h,043d98514607a6411h,000777d8bdeae136ch,0bd7f088080e3ce12h
 dq 0e0d73e1e3d6ded8ah,0fb87acbde1ce8c1bh,0cd8ae43c8c564416h,05bcae30c0f5acec5h,00ee8440f95041e89h,0e6a22a9f00cf0361h,0ad1477d40d8cccceh,047a8de4918b3fc53h
 dq 05e76a8a1b7c43ec7h,00e0df075d61f9ad5h,029758911e4480e06h,08f92cc27ff7bc960h,03c86191c50f7e874h,024ed6732fe5aff06h,0f782a96c0630cc41h,0ee124c26ea994dc9h
 dq 005388fd716e37cf7h,0fdc44a87704633a3h,048318ec91922ff83h,046d47fc5c373366fh,0eed5a68773adb244h,020649c8964d584e4h,04d03783e131b3f2eh,03017e752b13b88c8h
 dq 0b8fecb219dd7d0f5h,077e0ea946b290c9eh,0082189911621c451h,0a6c2d4c6800b8ffch,0fcc9b635b3c45601h,0845bd3bf34ba70e9h,0977bd68d125cc6d8h,0e23caf12269be2f1h
 dq 0fa06339b049b937bh,0b82b469fb203c279h,0f612838b1d6274aah,0d4f7d1af196926dbh,00ca2fa130ac69f08h,0881b655a18d892bbh,0eebce55c99c152d7h,0b6ececb4107fbf27h
 dq 0fefc79b07a16daddh,075c96b65a44ebea1h,0d9764ceb210286c0h,05a474c28476da654h,08de9a8824e94052bh,07cbaf4a28ac79a5eh,0d5c3a51c1678c645h,0321fca501e7c9f47h
 dq 00ddbe0132ce05406h,07ed66fb7ba23a135h,005dbe4b65f6c49c5h,03bb77fd7f0f65433h,03161f81113f84708h,0066b820c62815716h,01e091e172c8add63h,0816fd2e8cbb08206h
 dq 0ac705768a8692f1bh,0f70992628667cfcah,0ade669780374e027h,0581c6978fbb6c626h,0508658fd966efff8h,04c2bdb010b0c19a2h,06163c42a0dd17108h,00ae2b9e4bc02bc9ch
 dq 0461d3cda971855b4h,0dffa0bccffc06f73h,0219255569c3d0a86h,02b063c4f8a12d9c4h,09590d3f492a00a94h,05464e383cf9c138eh,05079a4a0269b2ee7h,0ecf077fa18cdcf1ch
 dq 0cc2614d10519200ch,00c72076b2a86cc36h,0a3ffc0f7dc5e5ce4h,0d42505b90382d75dh,0e14a671666f460bch,09bc02fc9ba969eb0h,04ef4b339634fe119h,05f731856849d3283h
 dq 0137785b598acb2d0h,07041d92c3c83d158h,04860779c22401404h,0701178bdbde2143eh,0537083a3cd9d32b6h,025f5a1b1142afb78h,04ecadf6577caeea2h,06d15a585e0197350h
 dq 0dfdabe8a025b6107h,0a8f97eee87fe8075h,0028546abb6941aa3h,03888aaa72158ef87h,045dde468871e4e45h,04bc59b35fdf6efddh,0e48da3d5e1fdb95fh,0e72963c6b7e0924ah
 dq 06181718f35e9bb49h,02eca72dadc205111h,0314d4639e484317fh,0a66d84b02f82adcfh,0eed3858944edfcc9h,031fd87358e09376dh,0847cca429caacae0h,00e9ed8339da5381fh
 dq 02946001628d16e51h,03a9d7be613271db9h,0a68efefa96eb906ch,0757355aaba983c7ch,0c89bf23f8f76f054h,0ec215afb8f5eb5beh,026e616f0af1e22b4h,0512b6144bf5de3a5h
 dq 0e9ffa47ea2ac2bdah,09b426d67a7d6f02bh,06fc7a8cd27aef2fdh,05b5c4aaf6f271e92h,000000074175fa0efh,0021037d086020000h,0c7ba10ca9a68b6d3h,0b25454cdf7912b0eh
 dq 067bd120145759d12h,0460776f55ca57e4eh,032cd62af9a917043h,080ea62e7cb49392fh,0ef56dc25194f15d5h,0ed92900b779b95b8h,01222173f459b98abh,0df9d35fca888e419h
 dq 017964fff0c767bbfh,0d26647624b477c85h,0225d95e50f425ab4h,0fa919d860043d06bh,06c37b35dc1f1c094h,0e24c06837bccb910h,016b2ee8b7d4580d2h,0573b2f395c28872ch
 dq 0f2ed366067b62d8ch,02af08e886f350fbdh,0139b56d3f563a591h,0b8f78a4694697c22h,018f154d9a3e1743ch,0f2e3965cd9263a39h,056bbfda1ec7b4d6bh,0e6be74491a1f1e60h
 dq 07e5e29f02d102cb4h,08becdcd439746babh,0d71f038e0d68d38ch,0babb849e42ef0117h,04fb8b144c95679a6h,01ddfb251a4c1a9bch,0bb9a78b5fb44c8cdh,05d0202d065590325h
 dq 08f1cc38554c93604h,0b0175e3a1fdd8c2ah,021addb2da76c9da4h,0ff03397500c8b041h,0abb006827be0ff92h,00ae89e41034aa778h,0ea57b063d56aaecch,0c8eaf22c2240414bh
 dq 0a166f3b0806a821bh,03a1b8c366eec6321h,0e6ee0caf217ca42fh,0fce05dc8c6dbe994h,041ca745d776b795eh,033a1b9daf85da29ah,0cca0c68cf7f80715h,0497b867fc82eacedh
 dq 01760622882851748h,030acf4f1e8a90370h,0317c0b00e2e23312h,0fff954d544829588h,059af5765806576ffh,049461ba735c460e3h,0210b8b22390f7a37h,03a0b5bf068923b82h
 dq 0120f4f43c7011291h,01add56cb3d35a169h,0d7b9e55bb7ad1ed3h,0908c8ee0d3b865e4h,0c1ef5a753ac3af8bh,0aaa5323b2bf6ecffh,08a55e044b6eaf75ah,07a6d0ad272dc32fch
 dq 0ba06579a9e5ef041h,0f0bd19cd5c360c1eh,0fea1b42da5893c22h,0461e01ec0c86871ch,03c58ec2351a5a4a2h,097c48a7aec9bf26ah,0a7cdd619985129cch,01101933ca74d173fh
 dq 02057fcf5de08d01dh,0082ed90ac1d5a314h,00d6073582c617e23h,045a83c0a55d369ech,01c675b98f5b4276ch,03e763db35a85de26h,0bae2f9d71ba4c032h,0bdef2ca3c1626e26h
 dq 0294370647cacfaefh,0be013c80514dfb2bh,0ec8c1b6010541f55h,01d24c5d9506fb206h,022fce1cb7211898ch,0faf92c5a086f21d9h,07c4f2af0670fd8feh,00185bcdc12d19101h
 dq 050f39979ebf9ef4bh,0a89609f345f8ad43h,036ece0411e5fbccdh,031fe06fbf5392bbch,022b210892397b8f2h,052a6b25c25eb68f8h,077ed032ea6333a29h,0c50f671c20ab6e77h
 dq 06aa1872510f083e9h,0d548fa5ad5192fb1h,0a60f393efb5a5baah,0aa06ace95a0abbc1h,03a301a605a91f5ach,05b259bb428de9767h,0aa70340db34691aeh,0a19457c03936e651h
 dq 08eff8e7afb3bb4a2h,08c816b8d2f060bc9h,095d95b01dfb258c2h,0a90774630e7a1e61h,03b931ec309bd2c88h,0f3d9a48e453ef7c7h,0dc9d60220e198157h,0312399e890c7058eh
 dq 0282be1aca6da8dd2h,0cd47bae7c90159cfh,080487ca8e0036988h,0a6d6e809d6e5df4fh,0b2c37b2c63c24c36h,076c2b2d7d6f7d80fh,0d59d5c51a7c38352h,0b3942bf7d76e02a7h
 dq 046eceb801b3c8e7fh,037f6e031a709a7eah,0e67b616f8c60491ch,007cfbb4265c8bbadh,02f12ddb05fa12310h,0b15c9a9679e84d8ch,0af876f2330ef94f3h,0ed9d8102c5aa7f54h
 dq 0ff111ebc9644be20h,0861d63346643d1bdh,0bb3ca8c86cbd7692h,04e96fc64a8dc4b9eh,012bffc2224bf7280h,0b90267dac8ca0e5fh,0ad76684a4a08f05ch,09618e1b452049d12h
 dq 0700058a8b5dcba8eh,0d481ebb8ee6fec90h,0012ccfcd921a716dh,090a8f9af84343b18h,00159f766d1773307h,0035c5e4d9a726443h,0ff8c365b68a671e3h,06f616472a0441546h
 dq 092df46a3d5c784e9h,091ad20e1a5bb8b1ah,0901fe99660b325c1h,07cb76d817a97e742h,077c9bbad5a81ac65h,02cf7123545245e3ch,0339f9b1e5d929aa6h,0c12878bbd0033107h
 dq 01c7b2c9cf142fd0dh,0d4d372a53d189da1h,0bf1f8a8824115902h,00dda5482115f0a70h,073e2316e2d6436d3h,02082060b147dd2ffh,0fbf2ed8988f626c3h,090a16ee2a647d1edh
 dq 0eab8cda9f600c0f2h,03a29026aef2298d0h,0ed6f9014d970acc3h,09cc6996c9e76039fh,08295d70d6579d977h,06681b0e25bcdc70ch,07584e143dff23cd8h,02a80677732faff2bh
 dq 09860f2f2dde7a28ch,05289119d5e0b9264h,0bd5bf4f4bdbea2bch,0d203ab3e4f20eed1h,036544a902fdbe975h,029fa3650eba18da3h,09d80cd00a5b9fc0bh,03962ad731dac09d4h
 dq 0d1981bdc1d997a1dh,06c33c512547f1ab9h,07ce0497b7da3aad6h,07a1bc3a1cb34a370h,0b3a746a5a8e026b8h,00b851852f2c5f58ch,02f758594e8df8286h,0093ed76463986110h
 dq 0c784618f53f650f9h,084b845fdadd42cb9h,0c17343b5f714950fh,0fb64947ba25f26ceh,010a683e118f55f5ah,0ead164833ae364b0h,0765459faeb674b44h,050c76401d450c367h
 dq 0d514df87b6a60dedh,02f65c0c98563078dh,0d0c9b2650d9ad306h,0d0b9b279ccac1326h,02a53f4a5e0fb2e28h,0ff9ab0c2b947ff37h,09c58b26cc2672236h,08fce11b5d42b23b3h
 dq 074a251d5b1aed850h,0137a920b6ad2a473h,07a447217b71cbad6h,08b316303e76504a9h,06fb31e75c1993c3eh,0a02dfde4b2510bfdh,0d7912a982f61a6eah,0e41b71d25428ef3eh
 dq 005b0bff32afe20d0h,040f6a807f9813492h,0860cda5037f35024h,0b8993632d5b3734ah,088e862f7715d8c82h,0023f97a47fc4ae53h,0683e461d19314846h,0243ba0b5121e7d61h
 dq 036d424cba4542e40h,0d58ee26fa87d941bh,0c808f8a5325ba3f7h,095dafcbc884e5c94h,032cd2df98c24e14fh,097ccc8f678eca235h,09ab71ee04fda49b7h,00442dfd589119e53h
 dq 00ab41b9df00cffb5h,05ce87b2e755de0eeh,00509bc2924079a9eh,0938c99d278f3d201h,0c5340635ef19682bh,0620744ec8eef423ch,08ad756c2d50a5f1ch,0bf2eda8ea6af01aeh
 dq 02e4d12c12bfaeedbh,07585dcb8ab5a530fh,0041a07d6840e69afh,0be86b51a4844f886h,09bffd0f45318d459h,0c35389f22cf846b8h,04141b3d6e2ba1039h,0727fb6ea58a01f70h
 dq 07be3978601a82de2h,0cd01fff551935be5h,0eba292d22e315374h,0eb0419dee007067eh,00398057d1b7ec3f8h,0b7e4eebfa054232fh,00918a01559083c07h,038245a1ac7d9a4ebh
 dq 09d6b1cfd37fedaf8h,0eef67103feaae176h,0eade93c245d3609ch,0bd43f7f28deb98f3h,0e305d1d7be3bdbbbh,0da58b8fd9353be2eh,0a435708d0667929fh,0dac40bdd1a2d5ae7h
 dq 0029cccf7cc0a4990h,02bcc84e92469ad1bh,0e020422022872279h,0b0edc31d2855341ch,077fb7d333b554e8ah,0504fbbb9dad855bdh,084af60eb281d3f9ah,0d9400000000000eeh
 dq 03894ba6254a5b633h,0892099c5d2ebc6bdh,013dc9189eac94134h,07b3b0a0097969940h,0cc08a19963c5efd3h,066642628172667bfh,0e995006a684814f3h,0d7e48f2295c593a4h
 dq 0048535cd230b6d21h,0a4cc1e7fc34a2139h,0ddabc88356860752h,0a6eb280c30c51b4bh,09f07a5bb0efb3891h,02bed01726113332ah,0ed1c145069576836h,04b5600043895cc9dh
 dq 09eeb5f5007ae2896h,0c4580599e3bd5e85h,04990a60abb29cb56h,025bda2f7447ba640h,0e7076c89f0fa4ba8h,0bdfec2ae34bc1145h,086a96660e62faa40h,020778bf51486cf5fh
 dq 08a3e3e5aef669b1bh,0411865910d9f876fh,0fe78ad8d6f1f5b73h,058df864ea91bb36ah,021f02c7683dd4818h,03e00101d0714b2b9h,09ddd524531cea4a4h,0fbd1f74301e83c3bh
 dq 0f975f871102e937dh,061f95ddc3f8464d1h,06ab939ac226d7188h,077a4befe8476f953h,01636432071efb634h,09dd5bf1c80c2975ch,05dad9d5e134acf94h,0f393bf1af3683e47h
 dq 0f1d0901a6792780ch,09c175f909f9d631dh,06f521c5ba007459eh,099a71dcd09fd2178h,0fc1c4b9882d9d5edh,0a2e0aa36c5d1668bh,0bef22e5e12fce328h,051caae5bcb87d7deh
 dq 01f8ed255430f805dh,002304d4a4490249ah,04deea44f35127348h,079c3a51c7a3dbc12h,0a9f52776dbc240a4h,04bb6adf148f6cb94h,0a16b5e565479dae8h,05059b98563feb0eeh
 dq 0e7a7561bcfa18a30h,0bc1b42789695b455h,0c16f62efa7e6a888h,02f3b80f9aad0e2abh,0e088dae75ff952dah,07700066aaab320b9h,034461d9823e5c813h,07bea5a49fdc9faceh
 dq 0e116cc871820981dh,02c8717ef7a7304cah,0ef2d84afbf72ff81h,0310ddf3b485b79feh,0ae5e34f4208f25ebh,02c92da18bd398df9h,0b8f9409a7aeddb05h,0b623cc1be66506bbh
 dq 0fc82a484879c9159h,0ed751851a1723449h,00d6221c6394c9a02h,098bc6dcd7451b85ah,08534f4e1def5ad04h,07aba28512d0e4026h,09dee844d91e43801h,00388b8cc0279a244h
 dq 0b2c4ae156821a905h,077c03e34c6a5ad8eh,0a9a6b39cc1107d48h,0c52410a2b0ae2e08h,00420c2051e4c70ffh,0797fa33472cbbdc1h,0c5585fea2a31bfd3h,054dca60de7fee6d8h
 dq 0c95057ebcacd16b5h,050479f29b2ecfd0eh,04fcbe49221afebc7h,0f79a775bff12e334h,06b21b0f039046eedh,0cc24be3c4ea9ba4eh,057abbe6833296ef9h,0f378958fab1e2020h
 dq 0c83333f37cd5ef8eh,0711074a7a0374606h,0a3c29de946ce3f82h,0d77a6999850ab5d5h,05bf6414e43e82a0fh,06169e7750a37b4f6h,05d41d2653a9abb94h,0755430d3e795dc27h
 dq 065a7d721ef39dff3h,0c10179f0c8a3b5cdh,00648eda3742ae39ah,054ae697a5ea2ae46h,06011cc29443d14f9h,09500b8b3ed3ecee6h,027909d2f1ddab936h,0d1afceef78d44102h
 dq 02d3bb61b5f43b375h,063bb4472440cf2e7h,08fbba82fc8478de8h,00c8467372b766595h,0962ab4eac552c236h,02f99823ec8c0b157h,0d680f26e5b76c183h,0990e2e5b0044e964h
 dq 0dd047c75438e246eh,0ebeb94542efea29fh,060a23e58dcb14efah,058bfc99d1e37e96eh,0d378a987e0114d8eh,0780086dde44eb45dh,01bf3f83ec6c7c1ach,01f44be6ae895c9d6h
 dq 03452124043a3f2dfh,04d2b3aff17f23668h,00f98af0966327a39h,0edf61c7c0a5130edh,0a983e18a31946f8bh,042a44dd1e7275f88h,0e08b4b3230d0e16fh,00a2b1e7a5d8deed2h
 dq 09eb125138b6df9cfh,0a4398e6bc3f5a849h,0eb55c916e3ca8733h,05be7e38694553b73h,0f8981df22a418498h,0de4afe3de9bb2c5fh,0f0590cd9dae134e5h,0e6822e2db081bae4h
 dq 073bfd3420c7ea9dbh,08e2de39e803cf1a6h,0ae634477c5d10beah,0a18ad00581f839fdh,0ea1344b92e394671h,0e809727ff8a6f3c6h,0ce83ce34ccc1ae56h,01cbc586c91b487c9h
 dq 0cf75734d12e28381h,0ba3e1de6afb17092h,0a0b451c4b8158d83h,005aaf7da4911aaf5h,009e85fa25d875588h,0cbd48598cf002a2ah,0cf1c4a0dce3598b7h,05af47ef8c70d185ah
 dq 000ae64aee2ab5e11h,09e8b3dd29cd03a83h,0075f58ba4e8ae046h,0928e6e91190de17dh,06e41e03de67fa6b5h,021f005bd518a233ch,086721e5c7781bd1fh,003d97b917ef15f30h
 dq 09f57a590d32844eeh,0dafd74bc0386b8f3h,0f9e631fa50d81c38h,05dc92d38ec8f1e1eh,0c7e150e13ba8e521h,03dac3d492d08f5b8h,06899557303efc55dh,008bca23c75ba9276h
 dq 043d427c78faba548h,015734045a1c1aa68h,0b3455cddb55f3c6ah,051a98149cce6c6dbh,0e07afca9dcfbf813h,0294af4d697f95ed5h,0ebfe0fdc46bc06ffh,0180dc5b158b6898eh
 dq 0df93de0312735a3eh,055f9484fe5a7c68ch,020b6bd9dfeae5dffh,016f881fe21dcf46ah,04ebbd7ad3c5b33b4h,044c7efe612e5ecfah,053f9cd051a79c465h,01c8a0db5ff1653a6h
 dq 08b8662f1e6c430b6h,020a63b0c7e743b30h,06771d6844be48a10h,0c1ad0f56736399e0h,0211110736d2a473dh,000a1e7204c8e63bdh,058505d9a40f3915dh,05b37761fdbbf3b58h
 dq 02aad4e771ae6f51ah,07748a448108cc9b8h,0d0d7bbb293dd0518h,0853786cb28ea1221h,0b99e92c45931792eh,0ab43fc9b82d43d8fh,068c886a73737bf66h,0bf353f77bb904167h
 dq 06ce780a7b320fdedh,037836746085c7d35h,03ea216f52cd8ffd2h,0f390ed2c01619783h,0a81d0aabbbff80ebh,01d2af2ef3dc1f0eah,037f835cb53475d47h,0eb96d9ce6b62ef9fh
 dq 0a7fdc93ece64f7bch,0c4a99a8a87520337h,063b4da7bf2096f5eh,0cd7eadaee98853b6h,03b8bae05c5993344h,04dead85f0c16c04ch,0e2782dc2e0d1896ah,0015a1122ab4d63adh
 dq 016f27d0d7ded04b6h,08158f09d2f101143h,0609a74c94ea74011h,06274b3e09d4ec743h,0d0a2f32f4bc9d37fh,0aedc9174c6ac26a4h,033bce09897a21282h,05695adce88def48fh
 dq 07721e0dbe8bb284ah,089aa27b68e5a9812h,02a104caba16d3108h,06c1c65e4631dadf0h,07fa4935243d30247h,0537d3b3ca57596f4h,0b485ab44cf2c4c72h,02c75217083c8c84ch
 dq 0f88c3daac44ec4f7h,04f8093949047e0cbh,008f7401d95fcd933h,00a03bd199609a333h,0fb7107ce36bc377ah,05816794a9a968366h,0ac3f0b6e8d1ceaf2h,0242da79d030c70f6h
 dq 0ba7c6267de18f417h,011fd6887c0db7997h,070973d0e7ec73e0ch,083dc763a8dfef242h,0f3a03d3fbc57f747h,08c0f22f38a2d200ch,079883e4874c67297h,0f9ca6c6f229e0352h
 dq 047df57ec0027e7a2h,0dfd1be904f269bb8h,09d97c9e3a675ce16h,0310e06037ff26e88h
 db 055h
 db 0e5h
 db 0d4h
 db 000h

elseif RESO eq 54
 dq 0213be2498c7a0700h,092dc03ea320fdb54h,0e2b40b205f137e0dh,0897ba3c8e2d17912h,08222c1cf5a486e2fh,011247f310c931afbh,0f3e54189e85e3eb5h,0a30fdfe488895595h
 dq 0983f3d137229d4ddh,0a4b14159a80b5aa5h,0fe39897b63b53aedh,037a980a655f80b61h,0dc504d531d2f2ef4h,013a3f09ddc81009fh,0b55b93fae9f37867h,08ed926844420d0ech
 dq 086e44187540fcaabh,06f45de449070d959h,0dd17e04ebd0eba2ah,0c144d44f843b4f84h,0d5c7ebedc706f326h,0672034402cc5eea8h,091f8090cdc46f217h,0616c195d7eef32bah
 dq 0f79f2d1192b89326h,006a45097285b93d3h,062564eb5107e1ad5h,02ccb56b074965331h,06c868b6c009cc725h,038b931a83542ceb5h,02d9c8cf2936ae6e7h,090882beac5673000h
 dq 08fcaf4e83a8a4d6eh,071f1c2bfe190b409h,0d9bcaa6bd6b30232h,02238e941262e5363h,05fbd6c284ec7a14fh,04c072da4d46c76a2h,0063faf1d10a43ed9h,0fe6c3d38d81d5dc7h
 dq 0762c6923a13c56eeh,00e6ff4bc04a502eeh,04029d98e2de3b3ebh,0d45a0477ce4e705ch,0b28d48fadaa13e5ah,05e21ab662461c2a1h,043db84cfcb9ca899h,0ea942c9e24603357h
 dq 02e04236427fb043dh,0e1f627ee6bf13a6eh,0c36050819d2b36f7h,04b34784247d433e0h,0bd6ae17a2f25c033h,0536805fc45b548d3h,0dac92dbcb0c1c03ch,0758ed73a74dbfb9eh
 dq 0b3d1af6f389dbd8eh,09d3c5e1a2f1bdaaeh,027d00df5d40448d5h,03ae90b13179caef6h,06e3f23a082947658h,05069858ef91886c8h,09dd8836963735dd8h,0aae1e6c1e9271e1bh
 dq 0f307c9c7ccb9bd6ch,0a89d0bd6a18a8f77h,07ee57f9d215cd23ah,0b01cc808afbb04feh,05a38620474c58cc2h,02f41c3fbdafa4e0fh,0c516f338bec0cac9h,01a9925195fae2c89h
 dq 0c4de52fdd0c935d4h,0551653ed6f6f6632h,0c7edcebbd2f9e7a8h,0e4da9b79c3dbadb8h,0ce506b15d9ef6387h,0ea86d51082682cc9h,02d6a2c1efad73f83h,078673acbfc5cef14h
 dq 0c4214a6830e5805ch,074f7fc707f5a025fh,0f822edd97f8612a9h,0cc196d36b51132f6h,0e831cf27715df2cdh,03babb33087882758h,0b66e76bbcec08e73h,029046a032bd22ebch
 dq 0efb6bfc1d296872dh,0c5849abf52563b2eh,043971412aa91feb8h,0441f4bdb4e23c10fh,02db2a9cdaa1721efh,01866f3c1b41cd756h,088276621258444d3h,05db60d5f61c2dfc9h
 dq 0faa7ec49c15f8712h,0e9b8fc844cf31a19h,0e09a9748e1738639h,0d9d6c3ef3072ed41h,0eb1b72662011afbah,0a716a4daa9ad4d04h,0be2bd3aa91f6f22ch,0f791f35ae24cbfdfh
 dq 0f35b8b9e88937e1fh,05b178278fbf48309h,0a1ab502c7992ca52h,08b0c831693b439c8h,04f82899f62fb5cb7h,08f6e2f7387f994ebh,05e4419ce50e76715h,0b28e6b26bb6c49cfh
 dq 01a4ff1631212568ah,0afb57df69c6a8f2ch,028295e37991bc821h,03ef4531764298765h,03fd6c0a5f9da6c24h,02354df3466ca3e0dh,034006915de00b947h,06607650c686f1873h
 dq 07741cf24448ea6cfh,01c92660e23f40d30h,0d55348e36c2cb7d9h,013a3489e977c2e4dh,01aecabd228fab95dh,00ccfd2b70dd58319h,0bacdba7b790bab60h,0cfa6fa7cc9e472fbh
 dq 05ae8c17576655160h,09bf4bdcf414b19e1h,003ee3ea09e6e88a2h,0b47f0d4bd872fb8dh,0a7215b4e15de73efh,024e90e1e85d55102h,03c4ed8f055e058c8h,0e4136a4496991e67h
 dq 042e2716860c5ef09h,07041a0348dafd4c4h,0ed3996601698d2d0h,0238509cb79c9ae9dh,0edbf06d3e4e47eech,02e8709d951ef003dh,080840c112574bdaah,096ad3c383b7962fch
 dq 070753e43f2609468h,0202cd372a865ca82h,0a3b404a88d10c98fh,0522e5f3e831d7da9h,0636976f8cb85df8eh,096046ff46efa9ac5h,07c22dab973313684h,06cb5b2fcae43fa0bh
 dq 06fa113894ec0ce93h,0c1609f518d27b3aeh,08da2fae9db4f434bh,0c120eb9f89c7c95fh,0131dab6565cef8cfh,01e618cbf3ed104efh,0c5db26b6b0a43674h,044f2cbfb72dc72c1h
 dq 086f0812a08972c2bh,0d8c88f1fe30b3fd1h,05603ec7dc826e9e9h,06d9e35ff89b5d222h,0a562331cec840709h,0ab67bbfeedc35e4eh,0a0ad5a46bf7becfch,0e9a63fef03f01c72h
 dq 00b5a538b80550193h,01a3c8720edd913c2h,0dce629694ec394d4h,001d9149bd1221b54h,054393b49d126a2bch,092e4339821cb9fdbh,0d6002166199b9cb7h,0754f0dce136a23b7h
 dq 0fd982f2efbb0f1d6h,03a001207a6f9c0b9h,0f8788c9b2dedd8e7h,0fa58d74a4af6f8bah,039abe3c349e1b059h,0d2afea6c5b81fd0fh,035d2eca0a41bd1cfh,0c0394c4b5ffe6eeeh
 dq 02eef910836d23485h,0ac8f07223cc08240h,0ff99d3e5ccf357efh,00fa3cadf17b563c3h,00e7a600d983cf6c4h,035cd5b331edcdb6ah,07e44533171ab4130h,0c1c1fab254189d32h
 dq 007b4a63ce19ccd4fh,0aff5be11dabcd7c4h,07877e5eeaa20b3a0h,080685ca4bda67bf3h,051f9bf14fb19f056h,00dc6363070bef147h,0b4f9b3be15d4a5cfh,09dfb4a0f2f6c7683h
 dq 0c6da57ed496d695eh,0341c885e83e70032h,03ec082956ff09e4dh,023e5550a23fa39d1h,052152cb0f46b6518h,05b47e87ba269b60bh,0885d28f8fed1f73fh,00a1e369c5b753945h
 dq 0f27d33c1c2ebcb34h,041d65dc8463310a6h,0362de2b6b8ed9e3ch,03d493016e5c34aa8h,0d8b7ce2a4dbef3e4h,041bed34a263ef487h,01f36689b81d00c7bh,071d25d6ab76b8a0dh
 dq 0f5d05b6a8d7835afh,0b5d073bd514a6207h,0456457053a22229fh,0ca0fb2fdfbec812eh,0f2ebbe139a221734h,0011aa1182aadfb8bh,02600d7b6b149c9deh,0d2a20888cd374430h
 dq 0c79c05ae710be593h,0086b9ff992c0bed8h,008d599a649c4d5bah,01fbdc089f9c01126h,0b0030c5d7223ff28h,0a826ff98722c41a9h,01524c40716dc54aeh,0a4dcd6090afe1669h
 dq 074d04ee077f4293bh,06da96dbafb79e158h,021b6b2f19e9438fch,02a23b449b77f3c90h,00b6e2aed1ec1825fh,0b690a175db3517a5h,02ba73167114203d0h,05ca12f194d49e4cbh
 dq 0a55f1d29758ec8f1h,00e5ce418e90b6282h,04bc6e664f2638f2dh,06fd0833ce8282bc9h,05f889351729bfd88h,0fe6d951af32c6eddh,0c9730bb35be66bbdh,03cdc6adb77923448h
 dq 0e8643ca8109fb145h,004ee867c9c714904h,0064163c81ba7b6e4h,06509eca5f10a1f3ch,0dba3ff344aa7f3f4h,0d7809d5186af4200h,06b6513af511ef5c6h,0305ba484e1516927h
 dq 0837ad30ba9f8ef65h,069f00e346469e746h,08e7c5693d8e52206h,0fafa0512c22bd3e7h,05ec4835a2dcd335ah,07bcf4844ad2ed147h,0fec6294df47994b8h,09668028f0d865c22h
 dq 068c5da173b26e149h,03ff0bc8ecb49bd8ch,00959dca6cf576847h,038c113ba0b642b31h,027a98d04243d6965h,0ce575a95e83da123h,066b3339a15bd83bch,084c041f633c8a8e2h
 dq 0220633c65210fe1dh,0afe1171f43508d65h,0a043a210ce21ef67h,01b0c5145c0b48e62h,05221d7047dd3be48h,05242adc32d3445adh,04e25bfabc7c6b062h,0c0c83137b2b94f5ch
 dq 0241b6fdb49bc7d12h,0a45dca1eb14af546h,00429cc6d5dd89300h,07326605ac7db143eh,0c00fb42457c88009h,0bd5a4a2133881b75h,0bd47d61b071bb23dh,0626c186ad376acc1h
 dq 0e26552b4792ccf58h,030ca789fe1ce5c82h,040a67279ff3e62d5h,0121e242910af8507h,0e114274ce82af47ch,0c380618fc447c68dh,022ed05e049a5ecadh,086aa30d89ea30d73h
 dq 000043d07c25c00fch,08c912e11e9e88899h,02947c3ddc9eacf4fh,03edd61f5954122fbh,0a251b7377541e9cah,0c573d4242b520559h,062cc729f42e8a5a1h,0176641c1ee57f4c0h
 dq 0e7660680ac1eaa9ah,0574860d494ad4b3dh,0fefeb8619e8107eah,0bdd7be887f810466h,02ba3f5f6ec6cfd1fh,0239636abeb2c4844h,095b6797248c860fbh,0c14b823a75ba858ah
 dq 09934471dbbbd615dh,0009b8c7ccd439338h,01f9368b45ef4a8c0h,023ec181470c34e67h,07f7d62fd6092b196h,01f9890cb0a50c407h,0c9681721567a54deh,0b50ad1693733efaeh
 dq 058036912347523ech,0fbbc2b3bfe1af9b9h,0e04b3979c2898954h,04bf03ac454261ceah,041ff1c05bf82cbbfh,047cbd952aff53071h,0d0132d126d87612fh,0511ac702b18a50bfh
 dq 07382220c903823dch,0e077ed7438b13090h,068760af8d717199eh,0f42c841f0df5f650h,0ef8aadb2b5b296dah,003b927bf506699d6h,077cb006a58071b91h,08544b69941ae083eh
 dq 0f379fae26890ac19h,0d7673265111f4bb9h,09a05ffd888852ed8h,0b541f7420ca8d251h,050c42bcf289908c6h,0ded4943a54925d00h,03ecc9a7f1cfc5aa4h,0d9898076cc63d047h
 dq 0b971652b5b83a27eh,06b26eef94b6384c2h,0aa94fe0c3bcae92eh,0352b34e0640e820eh,03d77fd5b72091b8eh,04a3d2440d487043ah,0844da9a27678ee03h,0c9c72c38a1b7ef78h
 dq 0e24802d3f860d98fh,0188fcf40981312ech,0c3b9c57c909ff42ah,04be4a8057a4b4466h,09be3d125cd4b4101h,065a2d45d75422279h,0af31efffad43beeeh,0b4a666d80a2a7315h
 dq 0c24ed2583a7bc8afh,0b1af38fe362cbdb0h,08b17c54d4b5a9feah,024d2eb63992a1e37h,02e9faaf907a438e1h,08c01ffbf3876cf27h,069c69f8653c890c3h,025ecea414deceee8h
 dq 02f8ea452aaa53299h,0a463a72b2e9c8746h,026f5d1228f839ad3h,0ceccf9d359f881a7h,01a43ffaeb5f9c817h,0b5c5cf23f6edf316h,0f47e2e93f87709e8h,04dd494f2e37f13b7h
 dq 0331bb539ea7a8101h,023d53f0e4fb7ebabh,0669cfd3713fdb988h,0473519873a096c0ch,07a9304c816964747h,0f4720b304c71c9ebh,0e53e4c0404af10b9h,09de91d4e0212aa41h
 dq 0a0b38a29420a2411h,0ba9e05e5e1833bebh,0927df7b0b0ba2c00h,03bcd8b1590a15493h,0284eee901b9a39f8h,0e529282ce3c453d0h,0b8ffea288dcd19e1h,0d360e1db23b95365h
 dq 029e211642413c625h,0a98c28517d95838dh,044ce79fb222797aeh,0e745f06198211834h,074e0425a708a30b6h,0b10b82f1023430b2h,0313a8bca8312b204h,0b3835172ac86afb0h
 dq 0bd42bf66cd97d676h,03340ea35851d28bdh,0f837401469dec598h,08ee40503345958edh,04bb0c91270d25acdh,04bfded36b3e79b75h,040765e465aa15ff9h,0300ed894675a6020h
 dq 06ac9513827a198c5h,0ec814a3cd7b18f6fh,07d900a617c453b71h,017a6ebf147ec5aadh,049dacf3dd84d8a08h,090373032b81dccc7h,08a94ee68901e9a33h,0605c42f85aa6e545h
 dq 01ec0c5d1274844f4h,0dfc0ae878e6e3ae2h,0c39935eba948f2e1h,07abf794f0cabc261h,0a26f1443f58e77f1h,0e631b85bcbf44609h,0017e1c94ed2d0f70h,0c42977c396301640h
 dq 0c2c149a6d734043ah,03fc47c3206c10ccdh,028d37d84831b664dh,0ccf75d53e6a6f3b0h,01f457001388e7553h,0c792a5d4c2d19011h,0765a7406fe34f58bh,0188002d6a3e76610h
 dq 0142feab9ae71d5e1h,0c536cdc62eb76eabh,065c539de3d1ca7b4h,07f98e9793608a05dh,0d03b453f9fa6ee67h,00134b8bde9c32892h,0634374d78e9aeae9h,06019fc9576637b3fh
 dq 00b1da15358a8ce44h,0d57a2fb7326f247ah,087fcd62869c8274ch,0859c5ce4a557b080h,0aca754b732b96a37h,09c8c86e258477f7dh,09b1ab9031f20ad08h,07902dc327297901bh
 dq 099c46e91607c1733h,0959c8a578cf52e7fh,093971c3105bb4afdh,0a9a8cb5f2c7031ech,07ecb724445e7450ah,07584224293cc32d4h,05bf7c22af10845f1h,0e0fc4f9d8166cab3h
 dq 0e777460813e6eeb4h,0534e692b6887f98dh,0456cf9e5283737d3h,090b0dba819616f22h,02c8fd01d9fbc84aah,06fc123a8f871dd61h,028972f0034655a2eh,0fbadadde4f9c5b8eh
 dq 0b442ffe26a9e5042h,04b0914d723c7e4b8h,0696c67aa9f25d99ch,06241bab0cbefcd84h,02163d504745d0353h,0e12de192a0fd112ah,0b85332e4b047ba0ch,09e099e0f39256550h
 dq 0a42d344b963bf014h,07cbd7167175ec54bh,02ae0cab1527f431bh,0bf29895cd1b2b789h,0c114232dedef7fa0h,03faf7cfc20f7f86eh,02c7aa9c46bd79f10h,08c59506036555a1dh
 dq 0fdc0ef3bc1f38058h,00c57f683f399f092h,085edb1382854a4d4h,06c20d31cb4561031h,05a96190bf138fa17h,0362042d368e3b0bfh,0122f0eb5d7dc66b0h,020eb46fc59056826h
 dq 02b5fe2f589c7f484h,064115fdec419b3ebh,0b530025344423264h,01258baeb057c063eh,0537dd7b6c51b3d8fh,0dc7204e0d964805fh,09791352c8daba4a8h,0561d615a62fd756dh
 dq 0512ba14e7dcbbff0h,04039c298af9a067ah,0e8f2314b0c5e728ch,003770b83d8ddc236h,0e2e8dda73278c9a9h,0eb7b04965d579d20h,0fbe36e8dfb686769h,0cb81c61198609780h
 dq 0fa5846aa1ea5c8dfh,01b967d7fd40343b2h,003548fcd027e2ef3h,0e9ad0ab78b6f5b41h,01cbe4badd1ad5368h,0ff722c51766cb62ah,0287e59bcdf601dd4h,0b2962be9b8258e03h
 dq 0391b6990e7d83a46h,099205e025c8e3b2bh,02945b8e415abce82h,0b4adb0b4ba23544dh,0f29ecc6f792c9099h,0559a35914a1937ceh,025aa68284652dd36h,0b728d7e1dda49434h
 dq 0fb7a294fdb50c54ch,070c544a5cc595f9eh,007f5cd84d2a14079h,08792b7986fd5cb5ah,0222dd7663fbccaa1h,0543966f327dff639h,0ca6170a349b9c990h,0511b1b57a5c9163eh
 dq 0bf268e66e96611a8h,05500b2f460779d36h,0f6ee794ecc85e047h,05858141fb83fc914h,0f8143e82dd3668ech,0607526d68cde207fh,06f96829c6eb6cdc9h,005615ec3c4fbeb6eh
 dq 022dd94d07d87a7e0h,09d44784a843e7508h,05b2091fe5eb3e7f5h,0d8981042ad64a1aeh,07d969afd9a3c89a9h,05427678c486eb33ch,08c21da8d40dc2014h,09f13b92e277402b4h
 dq 0cd89d6bd921a0620h,0489833652e13f37dh,0047b9638298e534ah,09dd22b80ff00470ch,0640caeed7fdb4b68h,01b5b76816b0a51c0h,0e0ace3f267dd25d4h,03c14f1d5ee8d034ah
 dq 0eacde1380fd7471fh,0a551a6091e4ff956h,08064b435c6f4acc4h,0cfea146bdae3c428h,02b15a7fe8158130ah,02c7ecd96306fb736h,0891135fb4d0a0a20h,0021e1c309dd136ddh
 dq 0418253bacd9d09d1h,0486fc8d64b442079h,06520548700b0f038h,02e0bdb6b5ab7991ah,0314a124fd55d203ch,0ec955aea882eb11bh,0478b93147849502dh,0e158ec1dfba2ad21h
 dq 00c5437fbc79714d4h,0b75c46101ec38dc1h,0666adfdc42514c6eh,0ce646cfd46f16d15h,06b8607e42822a483h,07ea6eabdb8588fceh,026138ada4b44acfdh,0265cc76ab4212fe5h
 dq 0479be33017f9c11dh,018b784e3de8248f3h,0819f918c6886c5a8h,0cfd3c105af9cbb60h,096f037a7a740d43ch,044d24f6fa62e3d79h,01c2539cdecfd17a4h,08878b56c33bd3c6bh
 dq 09a0a74c0a702b01fh,0376b485ceed23a7fh,06dcf8ecb533fc64ch,055579a0f72ecd1f9h,0790b2cfbb8740ecdh,039c223235a35ebfch,002f41c2b19f41249h,0765da17f6f682cb4h
 dq 0c90069f2b694a2bfh,0978240dfe003b609h,063412cc88eb719d9h,04c0819e2a1f531d1h,0ef44eb542fd6dbd2h,06f34c30fa2b774a5h,0dee0ec83eda77354h,0054b63bbce4f7c01h
 dq 045f4cb355b729c1ch,0a220ccf4aedeccb3h,05a588ddcb4147536h,0e8d75d8ed2924be0h,0ed0c05afc17cb6dbh,0a83087efc1f57513h,06384712906337007h,029f421d5efb799d2h
 dq 0d4837de897c6dc29h,0b045649dbf384533h,01344d42c2b2460a1h,0303b65d0d44149f9h,0b74909e6b154a5d9h,032588ff9f5d76c72h,0926f2028c8341876h,04aa04671cfd733c0h
 dq 0f61f3956ac918013h,0254911ed799dc9dch,04bace30771116bf5h,0054be9ce23c38df2h,080fcdc168328af7ch,0704ba73bcda77dc7h,0bcc3f6de8033c1a0h,05682e0c3540fd119h
 dq 00102e58cd3a754b9h,025e7ea15eca5bf2dh,089ed083715cee6b0h,07ee76d277a3a023eh,002bb2b84580c3921h,03c52f4f11ceba0ach,0463100952d89aa1fh,0b3639f1405883553h
 dq 0dda692e3752d0320h,088ae6472c2990db2h,06163e262983272e8h,053984fe5d30d8f90h,01d232cc9c5ad5367h,09bd96c6de6a78b6eh,0e03cf3d910c88572h,0c458fcceee944190h
 dq 02be5f2e2fa713e35h,03c7a5160972b28c8h,057657e550b3f3942h,085ae31d50cde33dah,04f7974a198ef5f0bh,0d0e1318986ac59a8h,08a9985385ff26690h,01b3dc074b70dd20eh
 dq 054aa7d83f8369386h,0af30e5c3825da47eh,0a2644f2ddaae4e6ah,0992d8133939e3c0ah,0330071a645b08c8dh,0330970a27209dfach,0d0b374d3571210f2h,09b83effda2ac6744h
 dq 019d76f270bf39828h,0b7f7f47b01a05b07h,0a24e10efd0ccc210h,068ece6cc9a166f19h,04b51d6997edb1281h,0491982146309b2f6h,0d0bb92fc6d089611h,0b09e14b544e10399h
 dq 00e59947ad5c1e59bh,04ff3fa75b2341243h,03a48dca177f1e15bh,094029e51426fbd56h,0c22c6f422971f4fbh,0c280b4f22d371559h,002f0fcaea62c8dfah,0702a2787c0d617f5h
 dq 0bdb6019fb1c0df84h,0c3b029a4e530b2adh,042af5d5ff26de26fh,0287026a9235f0b73h,024edbb780a90b0b5h,0a883a27d28d12995h,0de9964c5945c1701h,016f430789de3f09fh
 dq 0d6c7a830cbb0e087h,053b6eb2959c4e018h,0c5d18aef351423b6h,0bdd01c1d121a602ah,0753ccb09f7843c4eh,0b506717bbc9fb591h,0f184b94881378606h,0c3369a45e97ecd15h
 dq 0c4aa43d9fc709746h,03e43845beccaad5bh,06f39fe728584edd4h,0cff5db03f4d2c668h,0c139545112882142h,0e64460c78d54ab94h,0d528e8703d4085c0h,0e51b52a1c5f7d81fh
 dq 0b2881692c70f1857h,00b64c072d5c60edbh,0daebc906511b439fh,009e7f2926feb1322h,0c4b7c687401151a6h,0969d29777d652ec3h,0fa24fee5e7fb1920h,09db97d050af04561h
 dq 0da98ea2953d7c881h,0c46378a99f2ccff5h,0259b13dd70f31dcfh,07f1b38a89c5a9bfch,041b5f8fb939a04aah,0de7ad72ffae7f0d9h,058949722925baf94h,04e331ac28fee06d6h
 dq 0040c8db3f2ea8dcbh,005324968f281e959h,030f969598f382e1fh,099246832192b876eh,0a79dc4f71dc9a3afh,0ee687fcf2ba778abh,0280d1279e04ec71dh,0960eef19558a9d9ch
 dq 0881fbb1732a9cae4h,08f1569306ce187dah,0eb2329aa4af57067h,078dad65f45599cb6h,01e704449faeee9a2h,07359856e34cadfd0h,055e31722c970dc2fh,0cfe20c0885130620h
 dq 01a0f9f2c82ac0651h,02968aff237fffc8dh,0f02c0d27691cefabh,01bae881d86461f81h,0cf355c72527e4a19h,0f6fc98404cebaf53h,0ae58d9790b289308h,02b9ecbacb0067701h
 dq 05c656a6ef28403f5h,0639d817cbebc2c39h,02682faaab26e140dh,0165d09cbc78ab62eh,0af70c9591500efa4h,03b3670fc0c6cb6a4h,0108f55b5510d0ca5h,03c5a4e658bf6f586h
 dq 039ab026aae5bfa3ch,0964e1f47785b2f28h,0b255ab082298ff16h,01c4ed458ac1cf12bh,03c2e1c2ac2a7ce3ah,0720380cdf11bd47ah,0c0a8203a2b9fd5b4h,05c0ba8683e31ccf3h
 dq 0b00f132912c1b543h,08694199766b910dfh,0dabab22f62ca6e14h,03c15c9b2f19fe394h,0a85bdf8628f14fedh,0df7cfd5a07015732h,0fb2cd7e6c711a079h,0dfc72d89d3c29b4ch
 dq 057eb375431e048f3h,018fd3cc76b7c086fh,0f5d60065a80e0199h,0c2cec75cdd3051f6h,06daf6143d5470c9ah,065c8610843691578h,0b6e4b594945ef9b8h,0d205bf9baba4f4f6h
 dq 02751642ed0535f46h,0d53c3e92e4279e34h,09caf5ba2ec8a81a6h,0b0c70c018f272e39h,056d4f72e06174ee5h,018211c1964a98eb7h,0ad01f8d21ada98b6h,0d9d1a86638dc2104h
 dq 08f3448ab620629f5h,0b367fc7e6bb56287h,073dc60b0f7bca7b1h,01ea1c369f02325ddh,0c8f6e54be83979e0h,0c212acbc9c60022ch,0d069486514673e41h,06208df7ac7d0555fh
 dq 0254d9474b76ba316h,0190c52146a0538c5h,0b167a36a7d773e14h,00ed5cb384e64c24dh,03858847fa71c66a8h,08eaf9cf620f40d95h,0cd0915c1fc3de3f1h,02294d113d664d203h
 dq 0448fb4c96707d3f2h,0cc500d0a383227f7h,087e79640773021dfh,0ef7b8978d8ba35e8h,0c49bdaf21b6428e6h,03a0e47f8a8344817h,0cd54183945ab5fbah,01c72334cdfe6c9c0h
 dq 0a1e21f3adae1a9d3h,0aea1364c241d449fh,046491060e7f1e3ceh,0099fd115812bc2d9h,0a46714b53f394a1fh,06e194c1452a91484h,0ea470ad4cf480fc0h,07a70f1852737b55fh
 dq 01b5c31f58ed41863h,0d3f5671c1c4db613h,0f1f9ef78ec25a56bh,0bc7fd99669efaea8h,096345841e4d48c86h,0430874feb2633595h,0d32fb3898c86fbb2h,03fca1b5409daed61h
 dq 022a7a9555229b272h,015e6741f7804fa63h,0e74f799c10bf9f2eh,011e96b037b73874ah,005454c4eba558450h,0c1cf2479b3d8bf2ch,0f30fbbeb2240fa6fh,0191b4b31d98d0b9dh
 dq 0328b585065acc88dh,022479b01f6172ac2h,0cef999d7f65b57f9h,068ccfed820636406h,06f4557e6b5e1b004h,089286958279525e9h,0195c8c1f38b54a9bh,0fc6220d406aa42dch
 dq 0a83cecdeeb1300c8h,000d2aa00170e0498h,07b2156ab9eec2f71h,0fb120aa9793f5a04h,001a165df5f57c263h,0230e23f5b9fda586h,05861354060efc79bh,0d12d78a427976f30h
 dq 092cc8a0c8d5d89fah,0c40a2b83b5fbc50bh,0478456513b9c7d20h,0957c72d1d0f073f2h,055e78102173f3ca3h,0eda2314b98de8099h,03fe30e4791981110h,032f0705c24d2fb3ch
 dq 0199f363c831d32b5h,093aa8e189d6a5136h,06b08079eafe1fb2ah,0ed3ec36e92b3e612h,071c052c24da58e98h,0cfd99241d2bd3681h,0fd2515330109ab0ah,0e6e4613d5d8dacd2h
 dq 02cd1b00f7026c42dh,0e2ad2248d68bea39h,0fe45918922dc7a21h,038093bc88d7dca46h,07f198a6989030dc2h,0c9d1da56c8c430c5h,0b532f0fa2c38f592h,0a4946c1181ea1967h
 dq 08eb8e6dc4ba42268h,03ec51d43b512f287h,0aa2f5bd396763faeh,0d5d111ae0eb9df21h,0908d1a12d28dc314h,00097477361e62e8bh,0dd8a6caea41d90fah,0102448f2ae689624h
 dq 086e27ce25453e80fh,07de7b6630eb07c69h,0587cecb3f9d37066h,0ec7635b92bad5fedh,0d6639db3cab33ec0h,0432408073bed2faeh,027114fcc683f0249h,0eb41d334cff3846fh
 dq 0e8cf65ab6ddcd04dh,0c1014987062358cdh,0a0ef80d83e52dc7eh,0ae0b9fb2e4a64467h,046f410d5707d6ee1h,0d3d50001480f27b7h,049ebd64be0b22ca9h,07b436cb30eeb83e2h
 dq 02f0bfee121278dd2h,087b6d88cd50673a9h,08da8186f9b5cc7f3h,0bf87dc5964924203h,0c1460e28be2cdc92h,0326f69b4a81f2d32h,0009d67c2d863853bh,09a17ac377ce40235h
 dq 094bd7d65b41364a7h,0c57e878249edd378h,03baf46c37254c9beh,063bcee516ae006d9h,010323fb95c5d45c4h,00f0112b8636da055h,0d5f076d0a80b61f5h,012a9d32fc186333dh
 dq 00a1416ed4211ae40h,09e52fb9876f8a143h,05bdd7e5931842b84h,0994e89c4772495d0h,0d4b8fccf3c0655d2h,0fb0c8e76b3787737h,0ab1a9957391338b7h,08d96a5fb1cf2484dh
 dq 0c1975e196dc2ad51h,09fae9f0f20c73c4dh,082fa776aa159d15dh,02f0b8b0712e62f5ch,051edc4cb9c123904h,0392ad3df67d3f12dh,00f572046ee47e087h,014271795aacdd623h
 dq 059bfa01927d5d574h,09eddcf07dd4205f2h,035795447a03d1d00h,0b7607c73876f93cah,06668ae8c46b05757h,031822e127cb52581h,0164d96ea783703ddh,0c398b2f93468fb58h
 dq 065935a0bca2837f9h,03a4c8f6ea2d85345h,0c96bc66111a57481h,088961b602a5f3c43h,082ef87c1f43c8eb1h,0dc3e2b533336a6cch,04f686671e2155a32h,07b36eb926133c37ch
 dq 0ed2de8dd2616e035h,018c596ed1a58aa51h,0f5450463a0a4ce28h,0b8b555ec62003dc3h,0a82352e234524cb3h,0680d727ea7a3f059h,061a81a8689b1c9ech,045ff62600189a1ffh
 dq 06328f57e8d0fd8a6h,0876ac606ed79262dh,045a67883b488252ch,07a8a97738302d00eh,0bd18ff31490e63f1h,0626cd4942238d42eh,00be301d9c361c839h,0bc5eaa700b9f758bh
 dq 01cc9df94c689591dh,05dec7b20aa7886fdh,06c260ef9bd15fdadh,05d7b4f1dfaf40a76h,077f65ebb9a55d8f8h,057922fdd021e4f6bh,07de69de9ab5eda8eh,014e1e1b28efd5eddh
 dq 068b5e9ce2bc42f72h,0762ca251388fd02ah,00677427534066f6bh,0f9484769f0839887h,0f6bcbf3ae4b3d831h,0616f92959f409695h,0146557b9e7e86b90h,0a123366b8b4b67efh
 dq 063148fb7f22f779bh,0b56f0079dc082f62h,05445cdf43c35caach,03d93fe0debfe91eah,01300e310ac20c43fh,019f7eee34731c17dh,051b0eea140d586e1h,00e17ccf9d71b8e25h
 dq 08ee0763bbc146faeh,00e75324ff35cf21bh,09c7c4aa979192e92h,0b53d8f566be80fe8h,0ea014ffcb67e84c4h,00df237181e8d5484h,0c8ef36b495dec316h,00cab58fb57a324afh
 dq 02014d40f31a380a4h,01e695e8c0d493ab8h,0a84612e92e748a79h,0ab849f85e0a33fa5h,018ac798d04fd6dbdh,0e57d41a788fa73dfh,024422b9bf544616fh,0a59d6576f6ad0f9eh
 dq 0c6a4453d25036821h,091edccd5b51602cah,0235b2c02a309374ah,08b0c6ee6931f4761h,0d8720cff4cb8f857h,064e4f9e1ca4d59c3h,09d65a97a294ce95ch,0f8a36be546d43130h
 dq 00c0b0cc9fa04b1cfh,0b7ac526bbef03b8bh,0f89ffc153bec621fh,0d47fece21c3fb7e7h,0981a39efb03d7281h,0fa8565b7c834aec9h,02c7aad85296439fch,0beebc4776d050575h
 dq 0eab7b5919b896e1fh,0a42da1cd150f53d5h,0a111c18aeb7300c8h,0c027e965abe6491fh,090b7353d17fd8652h,0f54965e1a0a5df80h,0f07f01e87cb934c1h,0f6fa6b9d3ef5d9dch
 dq 0868d248ca3b8bed5h,0c1d4b188c2414604h,0e978be39adfd22e0h,0ab5a1f7f4f797cfah,04577a10731526d56h,0980db71d55f17342h,0404d250d2be3111dh,05cd24f13a044f098h
 dq 06eecf27cc377bb3bh,03f81e6b5739524a8h,0f495ba56f9e82952h,043d7b3a92aa20a1eh,00954ad5c9074e14dh,06b05f9624ff382a0h,05ee360ece2814b21h,0c870f854f8d59529h
 dq 017a3b281f5f2822dh,04bd65f3e1d7c4c43h,01b1545d007cb1f27h,00c9b21fbedd35987h,0af9c73bd0da9e845h,0892e3359ee3bfcd0h,0ebcb996c73f87717h,0ac12d62238a99aa7h
 dq 078af78f8587c2e7ch,077f5cdd47a471bb0h,0498d6494e41baff0h,0a0493dbe7fad22bch,0615eace3e2b399f3h,032d441d4e63cf563h,0d1f60141e4ce09bbh,03d4b4be3fdea6f15h
 dq 0f0ad33522769d219h,021b2ffa2e8cbfa38h,080f229a99a554c63h,0f67d37af9d4cd112h,0ab744b4c62d76d52h,0f201fb719afc5237h,04e550959b112f2d0h,017831a96e90ced52h
 dq 0d9e3076a67d41f4ch,0358efd1c6bdd6d0dh,0ea83ce5352061777h,0e7f3022e4d52b74dh,0ae6ccb5628e603e0h,0fa1338bf930233c5h,030cb540ae64cdbd8h,0cbcb8d94f66e62edh
 dq 09d3664d214d5b258h,0b2dce2a80bc12548h,00c3c6a13714ef5c6h,0f9f09e4c2ebb5f5dh,0d75226102fd1cb28h,0be92250b3b39334eh,05ce305325cf106b0h,02999f4f1bb979a78h
 dq 0423ddf9d614bc59eh,05b704d77faa684edh,0cadd4cde332f873dh,004c8c08ba5504fdeh,032dca9dfff9609a1h,048fbfbc7cdc87f24h,01b315c6d8f55eb2dh,0710c0cf68058906bh
 dq 040ee9d3ca6213e88h,0dd7ca5bb31ead6f3h,0a00bee8de25cb844h,0ac8b4b6fc44b237dh,0cee86268c15cd643h,06c59a66087d1d44eh,06468d647b8c64cbah,0810e17125d1f4a54h
 dq 09a9b1bd0208f4369h,0a7d6d7431d5d817bh,0f6b940bd24d91621h,0f44572fdc55a7dffh,0ec064bf9dcf309eeh,05cfff07dc775bec9h,0e83f314a00e6a043h,0e844be191e8178aeh
 dq 0b751e8de3b1e4dd6h,0398bcd0ad4fa6738h,0d98f8ab283b0e540h,090900cf9a43e06dfh,0e73d87a423f50891h,09e9f8a7d1beaaa6bh,070e103916fb8ae97h,05e5faf81d3e1fbd1h
 dq 016993801431fb292h,0a408c627114fdb34h,07b836af3c3929518h,0e5a39e1995ad354bh,0055d699a781ec150h,06a3f0a5ed442e54ch,08b049baf139d5e74h,0d9a98be3e49dacb2h
 dq 008e36725621c2d9ch,00eed97aed8a08365h,0735e6b384c4b04c5h,0ef334ba03337ddbah,01cc064c5da49880bh,06d6e3e1816e540f3h,076f13590b639dcffh,00d82b9824f3f544bh
 dq 0d5260291615282b8h,08c138525f1780a8eh,06aa573384c51354eh,04db5c7523333f9f1h,0491bb800b82484f3h,0e2670d38c41b4768h,03257e3fbdb748394h,0a158bd007aa2500dh
 dq 08a2968f32ae93590h,054c2ec5830ee55efh,07fc21dc0525a25ffh,026b7ce1343c1ffd4h,0a83ba1aafe92c64fh,0b1741733121e1c10h,09fdd735ada3e8c66h,03ab3ed009ae2fc9bh
 dq 0b7535e1c7775c93ch,02a32252e490578cfh,0de33e2b2f20e8fc0h,01ea79f6fb785c608h,0e091ab95b535c2a1h,0a3e7f2b6262928a9h,08ab751233eec98b9h,05560b449f0b17672h
 dq 0fffe0f580c87498fh,0ba18cdcb768f54dbh,06e90b3778b4618edh,0135c5e2b559f0c2bh,03aa62c2ef2bd4ae0h,06574a5eb57cc5970h,057a6dbc0cae1e666h,06f949692cbfd8e74h
 dq 049b158e1528298f5h,0bfc33c707c13e6ddh,08268f16b30964902h,0db4dfff272013cb0h,0128d33a94c0d643dh,071a6dc5cbfc2e7a5h,018e5de5fe50482a0h,0750c3b5992b70eceh
 dq 027a064397130a599h,0e5a64ab38666901bh,051fd35016f4504fbh,06477f82c21c6114dh,0eb7069ea2839b98dh,0d154f782394dfc20h,0eb6cccd842757d24h,047f25bd137c1f93eh
 dq 0f040b296a6d1f9b9h,025f8456c2a575a1eh,0075707f453c56ae4h,08e4d3ce9fb77633ah,0147a5c1bb2882056h,09dc3051c67b89b98h,0b195fcb09846c0e5h,0bdef08c45a7c07d0h
 dq 087cd94aadd07875ah,001fbc6ce36736a0fh,078decc0e0788aec4h,0f4f385f579416a04h,066cc32242c536c63h,08146669ec2447ed0h,0b09942297f63e6abh,0dfc35a8231541514h
 dq 0e4134d4b4eb9db10h,01a70a9767dd6674dh,01fcc2ebf892af8a7h,0cc173efd9048a003h,0acb17b159c8a6919h,0a1ec64f43eb97587h,064503b2d240e9faah,063fa960df372f5a5h
 dq 022f4a21d0202b942h,00c6ad7dc94666972h,041af052ca12723a0h,097d1c73053092ad8h,0e1e4f15ede55cecdh,0f98b802b6a70ece2h,0dd200ee37c7e31f4h,09770c73032e09580h
 dq 0ff300056984e766eh,0464a40adf128ccd5h,0dfb6aa4a00a7b06ah,06446324392edf2e7h,0b534eeb8a4671a02h,0a0ce2e4fc2267932h,09fa660b8839c8a66h,0ab9da3bd8e64a74dh
 dq 056f3789c861764e7h,062fc338bb5c7afa7h,0f62c6c23a75faeeah,00bdc4d51cb76cafch,070fa87929334e2eeh,03ccf5e9e2b1a67eeh,011390554a233358bh,07eae583793e9bfebh
 dq 03a936cb5498c7af6h,085e10fe54c933935h,0135e0199d126d16dh,0d9f4a9f2643ec2beh,0d875cb5019b1077bh,0a39d6801e9f13b3dh,0ff83c7d7665445d4h,06c27ede474f06336h
 dq 097002bde35d5c028h,041b6816aee1dcc07h,050b1bea1b2d64a80h,0bfcf7ca6a823eb42h,0fb5e25e1a86d00a0h,0e269d73f81ca0184h,0fa8ce5957a69b8c8h,047fa2da9a6c3a755h
 dq 0e6a5b42c24622517h,0ce3c3ba71d185234h,0d50f3970176125ceh,02c3af8bd53c8b9e3h,05da43fc73a4be49ah,06c9a8c0a4dffb30bh,007c149a1a21bbb10h,03a391dccffade186h
 dq 049f957ccb8af1a5ah,0534f529c7b4c2128h,04f6104236c5d1d9eh,0b77c2e8a09000b1eh,00be421560a37241eh,0e884678a45dadf9eh,05b787a51cdd1a18eh,01bbc15fd0eceac18h
 dq 0b83964412fefb974h,09d1294da6dc28c1bh,0bdd3c7fb8aa5ded2h,02158e0f00dd78d87h,08cf06d15855e6d55h,04bf87509e51b1d9dh,027feb4039d8e5f76h,029a230bf1d45247eh
 dq 08f74630c287d238bh,040caf7778da4fa22h,063b2e72922b03fdbh,007b2195da9fa4e3fh,084327682e467e411h,048f3df3336fe0f20h,084eda6d038776ccdh,026371226a9860bc9h
 dq 0b8489df78bcafd31h,00e125ddb5b0897ebh,02c984619b0b9ef09h,018d8de8be761c33fh,06c8fe6548441a411h,05bd9d6427bd2958ch,0625ae10d1e9ff92ah,014df9123a60022a2h
 dq 02cebbadf1aefe400h,013a6b28c6d6347fdh,0fbd2b9c53893bb84h,09aef125a05a5ff2dh,0e89986dd17747cb5h,0191eda121e4d5834h,015ce3733b93ff788h,09449ac81bb50357bh
 dq 0b3da066112b5c97ch,0cb237cf46c4eab55h,0ff9ee70ba3962f52h,01130a3b2947ee619h,0776a22a1ee6b4d5ch,0145db54f92cfecafh,0fa044f19c57a1d7ah,031b849abf7e99a4bh
 dq 0db917143ff53fe4eh,00db49a21026de883h,0554d88cafba46fadh,0fed193b129b8fd14h,077976806b702ba1ch,0ebb497925d4f85f0h,0ffb2870ec8368dcah,0593cf3e22b6045dbh
 dq 0c31176b9b2481045h,00c8a32d76e021c43h,011d0381d6a1ccb24h,080c07074d19e14deh,02d1170b18da7e8bch,0380e0b2add43cd0fh,0520c26644438a2e7h,018e4555ed6da7ea3h
 dq 05162f738f33a4254h,0b58e7ee0408f96e5h,0579afab7911c315ah,09cc0766e43ed0e79h,0918b892f64e83551h,0c452e6e0ad1b377eh,01187abb663d3e2c3h,0bb87880581bedcb5h
 dq 05f457cafdc75237eh,0072307c5926ea491h,08a3890f37da43ba2h,004bc4833d02f4343h,0bde249071cbd76c1h,04bab4b2169c5ca17h,0190313ffc006824dh,0438821b916beeb15h
 dq 01f6ef29c6d2d1ecah,07bb404bfe8d74114h,06d641db180e1cfe5h,012251364f1517d99h,035454de04d710092h,02810ca25a8efddd9h,0a4e14215b942e81dh,0f4cb743674eb72a9h
 dq 02f06c57c2e5f007fh,0ffcfe7f8e0a47921h,0d6c069c2446abc1ch,0c6527b1df6683775h,00bda5e3090d7491dh,084df2efa14105e90h,003a993be9a71992ah,06699a08d991919e3h
 dq 05608efe9400c20bah,0133102e02b9bcb99h,042498558f4dbad7ch,083e1c00476f04cdch,08706399d79bc48fch,01ddc87104b790e70h,0b2c2431c15581ec2h,0fbe82051f067747ah
 dq 0609e3c9385fe5904h,08249481e6855a809h,0d5c563f287ff6b8bh,05bfabfca5424a468h,0e24f4f4f7f044f2dh,06b0a64fe2e877306h,091db4783d80f44c8h,0378b336a60b97210h
 dq 0b076cafed1fa2f59h,0074bc80b453940edh,0c72b9f46214554d2h,029e82e5c251c926eh,015c95540773803eeh,0c8f5bed43dedf48fh,0386b5c61d81b9d8bh,00fce9a3f57840522h
 dq 0abe81b8e666a76f0h,07c381bdee383701ch,0d1a7f273145de20bh,0e967d752a58c9e61h,09920c8fc8d98422ch,0731d544f5f0b3396h,0d4af3cb37851c86bh,0bd81427e68aa916dh
 dq 047e2cdd5eaba1882h,02b6965c18e5c57feh,0e5191be440dc11e7h,09fa03115fda5df90h,00c0a5e86e743d6d6h,087e083653625cc66h,0143ac4d6807831f5h,0703fb3fad3d4c899h
 dq 0b760d08206351089h,0ee07d096e555192dh,009ddea511d4ff868h,0decf67f5ed23a349h,00f44ea6486e701b6h,08a98e704223e37e3h,021c3e52ac31d77e0h,04461a7a3b0ce8a29h
 dq 04579aefaf3b32e12h,0ad026dd895a93a2eh,053c1cecdc034093ch,006e370501491cf64h,02d98a2a4e2d075c2h,0efd8fa7a6499b2c5h,017158fffa6dbf71bh,0099b25bf6dfa95cch
 dq 006892f8cebe1598ch,05bc35448ac8dbf1fh,0f1736998fe450793h,03507cf538a0c0f42h,06068c3ae5e4c5d9fh,0b19e5313aa939a89h,0c1fbb4165369fb54h,095be5ea53707c0d3h
 dq 040c687409d1e71a8h,01cf8d7a3d3465df1h,0fe1ddaac2d3a5525h,06bea920d951781dch,049833bbad46b43fbh,0a84f1774f0310a96h,0bbc083d9031d3438h,00629682838786e60h
 dq 0959b91d2fe440127h,0deac43bc074ffa09h,0947789b720d33c6fh,0832fd08ccb7eddaeh,0d9cd3d0ab8a94b60h,0391e41c334d9c69ch,0bc1ff7e6de11c5d5h,0613802cb453a4f17h
 dq 02c7a4e2f5cdb1d53h,0410d8c1bd62135ceh,0951e63f2bd7c6152h,08ea1d9bcd8646d82h,09976e9f196776823h,0080d83bc09235b97h,09f98585715d9a668h,0f20e2d6e7247eb69h
 dq 07ac6b4a83d2ce579h,05389f93d06c29d2fh,01f1a2c49510e31e5h,0d41db0885b229a3dh,06ec60acd317a4ceah,0cb1705c364e5f9dbh,09b297c40adcb6c7eh,05092361d20e5c0cbh
 dq 0e08d8d4880b5a628h,079aee6e7df88fab1h,0e3b4451dbbeeba72h,0788d4c347f7d60deh,01203bf0877e97900h,0f10b07555e2f4bc9h,0d77c5437f10072eeh,00ed4a62e0e27ae66h
 dq 06d56885c0c0f093eh,02dea626f197ef9b1h,0d177dc216225dc36h,00557a58111bc5ab8h,0b1cfbc02f69f7fcbh,09f0ba8dc71ceb0d1h,05348d82f9ccedaddh,06fc403e1959d8327h
 dq 0c94305346364bb46h,09a5d38e1a85d62f1h,011f45ba3a5b4be5eh,0c92352f2d9ee483fh,07f5977bce27b3f70h,0d1fdf8b93fa3ca07h,01b832a2a708e4e42h,004a39547f661cd86h
 dq 0f3037cb01b9d1272h,050397758081ef91ah,0bbbf3b7b5daee937h,00e840ec6641dcff4h,0cd8f0484032a8d79h,08953e20d9dbaae28h,095d793995ea66b67h,0d2c7696232a88c51h
 dq 02abeaec9587da6a8h,066a07d660e274aa4h,0cfc42ff235c40cb2h,040c94981e53a2969h,096849f258749e8ffh,05e6896fb0e4a06dfh,0a1fd68f818764c71h,0d45a763d260cd675h
 dq 0b828efda31b187f1h,020d06dd5e0ec7b49h,0cb4ae85415a1661ah,04cc1f7ff795b2403h,0264d6a65769f3e5ch,074bb3a9e419974b3h,02814b8c6c5118d44h,08871f677b5ee07b7h
 dq 0ab5da457fad99f49h,07888cdd878af7630h,088504a36d310c915h,098c036663110bc1bh,0bd5a6285fd29b724h,033c706efbb116b7eh,0f5c3f9847b9431e1h,0503d2ba720aba532h
 dq 0da47da73a7b97b49h,02453805fbe84578eh,0da20da69ed05d109h,01f4de09bd290f67fh,07a1599c2744e12d0h,09eb560958a60dacdh,081f00f3e74dda39eh,0b9a5b15aed50dcf6h
 dq 051e7f403929a311bh,0cda37debac4c7fadh,089ad35ed17d56b9bh,021083a6113ca8a46h,02234bb9189f68f72h,05c2eb9f3691e2397h,0150b8c12988aca71h,0b8114d96654ac897h
 dq 03fcb72f5cec192e7h,0204d740795b11595h,082e4387c89f46d5eh,0cfc3a6b80adbd2c5h,0cb36e891d36563ach,09ef80bf2b7b4bb06h,08bd25b8b74dbe9c0h,0507690049d1a95d0h
 dq 0dc594bfebcf9e3cdh,08bb7edc15cd357c6h,01bf717538904d9abh,00a0c0227911f6fa5h,0dfe6025353439e65h,003fce0cae3065c9bh,010c292ce604bbb2ch,0b89cd86e0d5cedf8h
 dq 0221be7e501e8d51eh,00be77fd8909b396eh,0a5e811315336e4b4h,0be2a61f86da4ce7ch,08486321d14372d4ah,0503316c512c4f3aah,0643125ad7bb3ef34h,0111952cc1f787c95h
 dq 023c45cc3990d896dh,0e666d635e77f7fach,0a928501cb7674b5fh,015d2a8f88911afddh,0a0304e408266160ah,0e9010d147f6f6d27h,0c3813753af648e27h,00be7e2bfcf9a2134h
 dq 03a5852325acd0331h,0c9aa9c62a26ef4ebh,058eb5dfda40984dch,00c47c586bbb4f06ch,0660f712ff8ac2c29h,08a6b0aaf021c20efh,0ebe0465866362c5fh,090afcd2079f1f97dh
 dq 0447165beaa7cc106h,05c09114858f5a323h,0169c34bb7eb1fd17h,0f95d01b74fe5c194h,092cfe6211c02d081h,0678037b64c4e7034h,01ed9113c7e1509e2h,0fa36fd526f95c3ffh
 dq 0d160d87f1d311fcah,079266eab4d92b282h,015dddd6ecda8d95ch,0ab276eb3d44ee50eh,0e8c19d3fbafae45ah,02226e51fccd8d90ah,0aa09e0ae7d4862c1h,0528981626a523c85h
 dq 0bf05452f1effcb90h,03064608de071eda5h,08b5b441112509a57h,0dc3d8959c0a5e0c7h,0dcc7b9d971ff7b95h,0eec004a6ae435995h,0c24d7650d8ecbdf1h,03c4689b53ccf452eh
 dq 09c63cc01c08f210fh,01bde79219c29ef11h,00a8413bf108fafach,056a7e40079dd123bh,06d4db73fd3b64a08h,09002937d59ac2fd3h,0274115a804cf30fdh,045bd5d9f99755139h
 dq 04121125fa48df59ch,0676854b47b4c8e30h,0d84fab1a2c4f5d02h,0ee0cd7b25e268eefh,0e35890cd3a682779h,05b2e428ffdd083b4h,067889a0719da8ba9h,04197977060db9d48h
 dq 0becdd48a6b39d331h,04fdd6429e9108a2ch,0dabab114e06e6b54h,0014645e2c2a8e94dh,0ce3bea2c0ec51df6h,0477d4b882e2a6bdfh,0b93b2a664da8cb20h,02aecabaea0b42e91h
 dq 07ca961a76e68ebb7h,0cd1fccea7149fccch,0a4f6fb699bd1f101h,0a8caaa247f9ff483h,03234a39577f23c25h,0f9a8735ebab264f7h,0d9a53a080d275aafh,0394631f9d3c3f8b0h
 dq 0870adb679124807bh,00ed7a7fa02b9e657h,0e146f564266ab343h,01351b5d1d2cd9063h,09b6c322a05cb0336h,03fe14b3d58489a66h,0d664ad1eb1fbb8b3h,07205be10b064f248h
 dq 0e3e0ef92ef78fec4h,0ca8b8a2a175eb70bh,0c589e2f3d89bf88dh,0628ff29b5a4126ebh,05c7de3b9ed10e7cdh,0a61c9248f5113594h,0c517cfadd5dd25a0h,09c3e6fd2f496a3ach
 dq 01c8fa3feeeb8cae6h,0b91bf42369b12a4fh,0cc5c160247fc0935h,04525fe9dd5c589b3h,093fc6a0b15601443h,0de4d07de466a43ebh,0044869e6adb5e5d2h,0a8ec3bdd8c7d45dch
 dq 0afc9acd47500193dh,0917fbe5e5700d14fh,09e41817c73d759aah,0640481689a7fe63dh,01c29b81bd26cf2a6h,0e947074814104f69h,0e7c2eef0961de8f6h,0c7948f45ac53924bh
 dq 0a44ec89fb48c37b1h,0dc7e45e9d772a192h,05365d30c46e155b8h,060c7c2e82595022ah,0ab5bbdd63614853bh,0c5583f6230c89bb5h,0b0b1177594249535h,0c1baa9a8f797a688h
 dq 00aaf1922176cb651h,05547b3ea6dbb20fch,070574eb4e1a2470fh,096663b281a2558f8h,04b07be2eacdbd806h,0f65cdb805193468dh,03928f23ea51d1cf8h,0782495c36500aef1h
 dq 06b18d101ae8cbbd8h,0330a221d3b977cdfh,09d0b588e239e94b1h,09bae43cd09c0d4dfh,0a6cb34bc7931bc7dh,00ca1a0dcd6944ea2h,07b8848ddaa6f9ab1h,0373ecdcbab613ef3h
 dq 0c62c962fcc092f9eh,041e67aae9ca7eec2h,0dd3c4817b520d9dah,0812d4158a5d7d371h,013ff69d818a14b04h,0721c1358308506aeh,0fe4ea290a07fb620h,039ce39b110466bbah
 dq 0ed010309968b885bh,057c4023d06504b08h,04565a27769bec073h,06d24a53f45489800h,080bd9031d7b8d8b1h,0068336dac8839664h,0c08f43513fd48065h,0922f1abad2e2f217h
 dq 0325dc0107f7d4f45h,0437c8b336da65405h,02f315e8bce5ef123h,0e13af90f1ac171e0h,01093285dcdf788deh,0e4d0a5ceedd15403h,0c172411a783f8bdbh,07b61ec8d519f1b02h
 dq 076f0101d5d574178h,0c1579e03fa83be40h,0846d463aee57c522h,0033b543c7d5e2921h,0287643e7cb5502b1h,0bac49c90110f4780h,040d00faa6432264fh,02fe8b65399f03226h
 dq 000145566ee0f46b1h,0f72bb5f7c0147a45h,0ab8648b8195f141fh,05c0f84fe80ae53c6h,0120c6a96fbb6ffa5h,0bf6d2399decbf6cdh,0775eb1087f193ebfh,033b357471fb54486h
 dq 0f1239e69fd5b1d1fh,02ae6a07fac1cd1c1h,07782d34051d60dbfh,0eeac0a2c39ea9161h,0abda393d7b614090h,0ae3d9f0b7512a3c8h,0b0a4e206e0f79dc3h,0a4980895588d707ch
 dq 0d778db72cede4460h,018262ddc74d024c1h,005af28d509d2cd8fh,07985aa574c53623fh,0d2f09e13b1aa7d0dh,06af5d81f5af1de55h,0c7fb2b8dc136534ah,02f6222cb1304a179h
 dq 03dfc2e587f018d9dh,05c4c018f55156369h,0a1b3a579129a8e5bh,0409189e1aca54bd7h,053076385a7d6b845h,0adb46ee1c752beb3h,07bd019ab7abf0b57h,0426533f70fed8dbbh
 dq 01f40d61abc81a9a1h,04baa27a708819734h,0cac5809aa2c04f1eh,0934c7fb631976e1ch,01ff2213bbf754fbch,085a2f33a91e00129h,0688ba47d77b4b4ach,0d1c60735fb60f6e8h
 dq 04970b1cfb96f90f5h,04c6c85cd09e253e9h,0ca430d83bdd4c16bh,0b3fc215891c45705h,0a66dda3e60b400afh,0fa80dd296d756af4h,06b8505138cb3b480h,0be82ec6a547ace70h
 dq 00864fdb80ee93557h,09e02f0e1cde8294dh,0e70114e48f41ee5ah,04894c58c802a8b82h,072cdc90d6c9ae879h,0d6c0d5cee97422d4h,07ab053c84bc4edb5h,00b09fa043b5b1df8h
 dq 0bd268a9056714426h,0504b8bf4cc67fd3bh,0613cb8f12ce714eah,0c39a42b6d89194c2h,06a510819c4270202h,00b229f000b2d8500h,079647714b9ae1addh,0fe5a6dd6522a735eh
 dq 086ad8e370ccb7987h,059e6f730a4d98189h,0672b5892ae34fe65h,0dea0864763e9bf11h,04a0b72b05f7c26c8h,04392c31bfc6c5eafh,0f66ffcbbcdf4bd8ah,0a9cfe82c2e49530ah
 dq 0c7f3c698a29080abh,07f15f07a2d58eae8h,06f3d66675222c5f6h,0fa5fe2685ade4ae6h,02a8ae362082697ddh,01d530d2ea7c5113fh,0b7dc44193cc0ade1h,0121bba8de25f204dh
 dq 030544cd3b3cf73e9h,0b586d0dc853b360fh,0fa5ddbf79e701f53h,00ee174ed27780db7h,04f09d5d41e3180f5h,0b21e155111d395ceh,0cbc53d424e753409h,0954bce4c4be112a6h
 dq 0dc0d6bf9a922c4ffh,0c4ebf14f10bdece4h,030121df34d532812h,0c3794d500937ac36h,0ed26aa1262abf949h,09383a81c2238408fh,0aac9193124664eceh,003cf5bb973498ac9h
 dq 0738c72748f3264f4h,048b828c82d094a65h,02b9b35effa8da95bh,088f2420cf5a11c3fh,08fb9109534175095h,0bdd70c8b4cf94557h,0a4639a11e5aa8667h,0f66d378cd31f31a4h
 dq 07cad2fbf4829355eh,0a11c1911b75de554h,069060f21f4851febh,05baae35b0b17f28eh,0939c04bd0802e735h,0dfccdc002eb5f840h,0bcb537f3f5e10d94h,080841232c0c4586bh
 dq 03a50ead849c0a3adh,0bf367f3535502c58h,0923a4778aceed9b0h,072dd7d1024746298h,08d682b4af67fc77ch,0e883a28d872fdb09h,04a3101e3d2e98159h,083040b7aee8a4615h
 dq 0240a9916bc173bbah,03b9c3550729f6864h,00b63c840bd1e15c0h,0efa042748fee9816h,0e3916391504e9c9eh,00947083a6a44f2edh,0bf8021dcd5e6ba66h,02bb0104b140cb3d3h
 dq 0b55001dee172c6d8h,04ed576629c25a721h,047279ce3af7a24e3h,0ba70f4929e8d4e42h,059e5ea7b835d9595h,0098c62850c9081beh,08c74ea126002f65bh,0b75e3a68f1b48948h
 dq 0b501bb7b66e0ae5ah,0d6066538798c711ah,08dd14699a91ede89h,0b8399af7180247d4h,0d7425188731d70a4h,0223ecc8e40fa141dh,08d2f3f0ae1e30c19h,00334e586faa76566h
 dq 013f670d31e424011h,034a23b6e438b9fc2h,0d47d8acb0f90226dh,0cb0b9f9e9c8196d0h,0c32899c3aafd009ch,04d99f4bb9b368e81h,0676bf9ee0baea3e6h,0cfa916fcaec95d84h
 dq 09503d70048a24aefh,0f5efb9c2fe824937h,0aeb2b8fbd1f5d53ch,00f5a5d71ff68b666h,0aad71dacdd6898b6h,05068ed9d882c8a27h,0a840fb020b6cfba1h,04bc2a8266814a4d7h
 dq 07632a550ca09e494h,08389ce108cb77e8ch,0a8694519c92f1564h,06bdc1ec7592ac0bbh,07055d7e88b0d0251h,04805f0c5a96e631ah,0b3076550f6caf438h,072d9f3ec75170b1ah
 dq 04e920d88a550611ch,0b397ab9f523e7dd9h,0c298d8e3621a538ch,0bc5b0412992e2677h,0a7f352c003736e05h,08392a774534f6b98h,0a14eaefa92addd02h,0987d083f60a2531ah
 dq 0c6f38bd695914966h,0291b844a5cc5a606h,0231be1000a97cf12h,017667f62886aece4h,0d8ab9e12ef27b571h,04fd23cf06c0adf50h,0d45852d5b4086a89h,037eacf0d5884fda2h
 dq 0095218b32694e4e1h,0770a1aa38e3b7d5fh,059525b2042a12f10h,05b9ad7abd35f98b7h,08cab1bef93957684h,0cd3661f3a2dd4096h,0e54e64fb09bcb083h,0e1d5d80e32aa99b4h
 dq 09e9622d6049a7872h,061a0a61eea51c99dh,0207cfed79525cedfh,0203bb6687b506e1ah,07baa86a9686932edh,08fdd4a4e26ab0191h,0edbb9c377dcb294dh,0f304bcfee6ac1edch
 dq 07f1160c7caea0f21h,05a08d1c5acdd8f5fh,06de2becbf5cfffb5h,08c21e215c9a4a76ch,044e916143e8465c0h,0e473f7c4cd7b6ebch,05d831b13a5b294b2h,0435d0fe5457df5b8h
 dq 00412c33540ebb943h,0074fd43f9f942d70h,0bfc5cb134f68b8b6h,0f2be720c9dc7fb07h,07b102a40e87af1efh,053f1b7fb1556fb3eh,04b10e3ed8b82b3f8h,039765fd5021c283ah
 dq 04cf87f7ab1a71029h,06a781e37248d8654h,0dba961cf20b77a16h,063c6fc214944a7b9h,039e2ec48385fb05ah,0709d2151b8e9a934h,05ff9de42c5d5089dh,044d2337bd129223bh
 dq 06bf4e3dc83f6d595h,08c620f0c221bcb4eh,028cae3ff38b4f9cah,0465f5ce9709a1eebh,075e73f67a104e84ah,0f92b1cd2b26df53ah,0bd52cb7536fb8ccah,0163ec266abe05244h
 dq 01d1c83f60211c669h,05f52f295c1ac8f5ah,0d9aec0b8227b2072h,07f54eb2c5cb64072h,07214d8b5f9846f1fh,08800911ba57358a0h,055fd8b1cfe740dabh,01f0373b2c6650a56h
 dq 0c61024e2fd875a3bh,05f7eddfd88dfdd23h,08886ad167786eceah,054cdf880c8c328a2h,0441ce7f28c4ac458h,03e49d31c86db7f37h,04622123680d929bfh,04f04c64f391cfc40h
 dq 01c6e32e2c234b098h,04c40afa768140bc8h,061898d22913f4d6eh,039c87aa8ab9630ech,0dde2f600619b65aah,001d08e2a89dc848ch,0b8395d5017bc5fd7h,0f80f72d76dac6d03h
 dq 0e8156c88de2fb701h,070373602dabaafa4h,0a2864a8bf6bc1478h,0594ce91850eb7d26h,0a1febb485858d978h,01f3f0fd4bc5a07a8h,09cc386715d0ae689h,0fc90fe25d61436fah
 dq 083f043a52645e4d4h,03bb9789d060f449fh,03936eee1b1572f08h,0e50670b657b8413bh,007d9798039280bdbh,03efcecef8b01c6afh,0d1f09220d6038a0eh,03dfdb5d08ae96d41h
 dq 07a91694d73a510a8h,09c4d8bc4cb9c785dh,0c2bee180c3919f92h,0d8df38882b17fb19h,06dd14f6311e268ach,0bcb0acf5d6fcd174h,0f643492e70b937d4h,0a8e3a329f2eb0760h
 dq 012df751e8e4eafe1h,082c79efbe7c9593eh,0a370e4528503c773h,00f8cd826c61d85e0h,09c13f1e662c187aeh,0b1773aac87bad0ach,0262a5d5969ef066dh,0410eb346fa56bd15h
 dq 04d52127d05035a81h,0c297d19c47b91505h,0531a6c84dc5eac56h,07325d7cba3ab90bch,022cddfde4d241bedh,070891b674fb9cc3ah,0f279dc6be74bc6c1h,0a88122b8c3f6bd70h
 dq 0b423967e96264aa8h,0989f4bdfdcc64dc7h,01dca03a2b6ddc70ah,0296c8c4cb761e8adh,0a6bcc56b332f91e0h,00af9af65facd963bh,076120f389bc37b24h,055b17b1a8f398217h
 dq 0cc0491dc42f839ach,0279e2efb26f3dfc9h,043afe9a651d75114h,03fc800c510cd0396h,00ce44f600484e6bch,0b9902f1e26b734dfh,0101bf9c59466a789h,0b151f3ce62ca34dch
 dq 004416d5f156ef3c9h,0b9f1cadfa700feb3h,026e340ddef67ff0bh,0e63bda5a1fa322bch,066dc83a6136effd8h,0899d05bedd43a8d6h,0d9f99c49f5451cd2h,0866495464c7d88beh
 dq 01f2cd27bf369105fh,0c2be25c8378f3932h,097fb9748bb3a32d4h,0986948d9281d71c6h,0ad511f6e5cc6446fh,0d1858fea588851dch,066681482ddf10295h,0017c5367e7cdb4e2h
 dq 02a83eb5304d5d70eh,0e4075e145464dd3ah,04585cf21edac3832h,0eed9788e53dc8a2bh,0086746ecbc3f9e18h,0db860f85b8f99b75h,0e368ab14759e91deh,069befad66eb69a9eh
 dq 0e23b27928ce01f11h,0d099e2f4ec85468ch,06377ce21606e9c2ch,03d135a591ddf7250h,06a70e256b03ec3eah,0b09ec162ee106ba4h,0df8cba3d7988b8aeh,0ec1dd36ece4e0a31h
 dq 04b93e30651876101h,0c21ea44b2d53e677h,02eaa05a26d32b4bah,0e50e43d51415d288h,0d175d532c878417eh,0b32c389e559ceac5h,05c4da5692ebdb349h,050f3f976e3d4aa33h
 dq 00d39524a1c69b463h,0055e1f4ba1caa8cah,08a6e8f20a7842de4h,0fe621ed3c8286c6ah,03e679ce1494002f3h,00c59ce519d023b9ah,072893748984d77a4h,0f97d2c22f4a8e9a7h
 dq 071c2b9ebcfb50949h,0119d857759f9446eh,0cc5ca6a291b19068h,09550a03b5f24b4f5h,080c248c844d7cd1fh,0d2d84750853ae50ch,04c64714f001fbcefh,08abc92fea556b8c9h
 dq 085c0ae5ae20dcfcah,0d33c318526611896h,0fc5fde143fb83854h,08ba7083cc5f02fe2h,0d6beb9380692c248h,0cfa322f716ab9c78h,06dbeb1a5d741ceb8h,0cb2fe35b7fa8badbh
 dq 0d1150cdfc6a2bfc9h,0bfa85126add3ee8dh,03816ebef35c6b4f0h,04439e45d554c6d67h,0d28b4e00a05c649dh,0289bab633a30fd08h,01ed51350279585b5h,06819ba5870b89ee7h
 dq 0edc4aa65755c9bb4h,061d212379818145fh,0398ce77c98c166fah,0187cd72e524d6ab3h,02c9014f5acc5792ah,0b538972c6f25fb64h,03afcf3a0a5e4b9a9h,065f483c0a374944fh
 dq 00a76b10a1af4a682h,057019f2a3b58d1c8h,0ea47ce7d3fc74ecfh,04ccbaa8637d8c55bh,0d66dfea7139127bbh,013ed473a07c615b9h,0136be135ee336f52h,096a8e664109bb0d8h
 dq 0ace1bb55024efec9h,05a0e87b01c4ad551h,0f8aa625ae5188d69h,0ea64a8852b942671h,049ac42fe4ff64871h,0f4e08191b06b66f6h,09979140f6b67bfb7h,0b991103d78b5033bh
 dq 054c7908c1fda11e2h,01765961d6a473cb6h,0a4a6b6659205aed0h,0213fca66892dafd0h,08f35a3e5171112c8h,03865c5673f70cf21h,091412063e1efdd02h,0f94d33ab11d5ab20h
 dq 0ac6cae341e3540a1h,05cdc0f0666bb935dh,065e6f55ac22dc9c4h,041cb1dbece163c7fh,03cbaa64c84b5ff48h,09556b949485dd2b5h,06782dbab2fcff008h,052ca7e82239d2fbch
 dq 03ae52411551e1fa3h,0dd5f265035a09de4h,0dc013c440244763ah,0bd734dcd4e32d136h,097f8c927bbecbe3fh,032a795e363c086cfh,0a18e1d0d49109e4eh,0db416d0f7f08d40ch
 dq 068e55b17b283a167h,05b1c18cd41b0bc52h,0725668cd0b282721h,0a4dc227984049a33h,0d557c0d22195e951h,0888136450f1a4fd4h,03085968b44b0b775h,086173c96529ac452h
 dq 07968e09575942d50h,03901af976c581eb8h,0537ff47502a3261dh,034e5c30b9d828d5ch,049df42af691974d6h,097539a056e36a8a0h,0d7748ec55f4f0279h,0c8e7e6c40aedb5d0h
 dq 078ebe91b17197b45h,0df68ab7e4b8c9fa1h,02ba758e1ca5831bbh,0db37a37a1b2e630ch,0b1e92ca568ac91b8h,0a75a8ecd09d03269h,0572797e109f8b86dh,0ea61d581fac300d4h
 dq 0b2d96cfba374ec5fh,04d215e6bc6edb5d3h,026f0dab610d9650bh,0fc7b45ab66f3f288h,07a7c3e86d986817eh,0c59f6e3e860cadd9h,005bade9302d7bb8ah,0d81c3b0b25ef25f3h
 dq 052591e93258c58fch,066a28cceda4dec4ah,0bf212d1e63e9d6a0h,0a506a895a69d3e04h,0e132714884832802h,0e89de1e903874770h,0dac38aefa3e35f6dh,03f7405453aab2bc9h
 dq 06d7ab9c309cd558eh,0faf4cf838884dbe0h,0e7f3114a7e1e34b0h,00a670cd24e7659b5h,0d819e9f9b868425bh,03a27afa40c3d5579h,0e755c526154aa254h,083689f9c1c8ce94dh
 dq 055c6b4b44177fd4bh,01715822da0371a2eh,0f288cffc9d0e9810h,060cfb6741a019389h,0916d365a2acf2782h,07556557adffa934bh,0442f07dc8721d5dbh,034eebde025165c3ah
 dq 0d9d551d013424630h,08e7d8ef02ed4e429h,0adb3fa5b557d69e7h,0053d4a6622f25a7fh,093f36aaa797bdd23h,05f3bf9e73ee6ea3bh,0ccf14fe2f60cbf01h,0d76db2ea29065aa0h
 dq 0eb0df4ed47d9a181h,00c7bc64108a5333dh,00d363f07804d9547h,07ae64d13233d2b5ah,07feb16326fb2b578h,0e01904a48ec79c88h,027fded1dde243339h,02abe5f4ee7254a2dh
 dq 075c6e705b8388a48h,00146bb8654109c69h,0723620cd137edfcbh,0236f67e44589884dh,01e934cb2d9d7493fh,0d8e8819069514a39h,03650491dbd403dd7h,0c07e76cc75e25b94h
 dq 0c7eafc5f899ccf6ch,08e479ef68e4f2b81h,07c76c612bd48bd30h,0078fdc413762876fh,08c512eba8f635ec6h,02f514de7a5bc509ch,0b61c7e908d95214eh,07b1efaac33e25f7dh
 dq 013075aa98e4c3665h,0e878f0a722a1d2c1h,049d0c62832db2183h,0d2f63467e737045dh,021f170ccf4776497h,0fa205662e35089b2h,0dda3d9679a08d754h,04ed7b380c9cb9a78h
 dq 0ca23d8bfa0a83e83h,065628bcbb5c8a1ddh,0181abb6a668fad51h,098f47a0ef3a98f03h,01ef0fcfb755d6d42h,0f137ce9233575a56h,033fd47f63e03f652h,06a924aa2a09e1272h
 dq 05d905d47ae8e6a84h,0aaea25658aa6a619h,02c601775f4233bc5h,041c2767de99aa7f6h,07475ea84a36fa40ch,06d72a515bee04084h,04c3ed3900638b63eh,0bd43bb5c78a9c0feh
 dq 0ddf90c832de59a98h,0c4386f38962bece9h,0d4a3f34965a1afb9h,039b21deedcc52865h,00399e6853caa7141h,08bef7ab640e79064h,0501ff61742ee4323h,02b9a54d6ada7cc11h
 dq 0e3777171eaf9de22h,069f00fbc35bf7d22h,0a4bea8af72f1dfc1h,08dfda500e97530b5h,04eac7b6d4ea2f775h,0adca5594d39fb3b8h,0c9f705f2ff2b7b53h,03be5530c062ecd9fh
 dq 018f25af58af3c9ech,0879445c91a166dfeh,016a41b49a38471f6h,0d8959ed734e40631h,05c9340598bbaece0h,0f3f1c6d6fcba08d7h,0307afb11278550c3h,0e0fb3f7d989659bbh
 dq 069f55f97a48e242ah,0fbd99c1f70bac33fh,0784f657a60d046f1h,048cf6557e5d357d8h,008258f21445c5f86h,064097cdc99bf5a8fh,047df9349c0513272h,0b7ae7c1c06bdbbadh
 dq 05481f9594ffc5b60h,06928ff8d0e0b72c0h,0515848de589d1d62h,0a5e2ef8d741e8eabh,0831d234273650e8ch,08f8a000baf2a70e9h,0d218ffdb45c0a9e9h,097374889540c8bedh
 dq 088d81bb4bb273f55h,0d514cab402d7453eh,02260ff98b9396275h,0f1f4d83dbf3cdb0ch,09dac75bcd890a7fdh,0076c1b2b16eec1a6h,06258f63ecfb68a08h,0d6784b32afd1c649h
 dq 023798ef039e25f8fh,0c2b3a9bb70a22801h,0a41c747b148a1ab6h,08c9a33fd1a8f87e1h,0622b256791406500h,0256d25fd52960917h,0754f5a5221d91c4eh,00d1959558ca30618h
 dq 071e82968c5d9ee9eh,01a7f8c653be324bfh,0c95d552484456106h,0659617e5a6d30505h,0ad38b72270c5035ah,001bcf0b1e69510e8h,0e61679fb36150fdfh,0033d2b44e744e451h
 dq 0cfee6a84689a3be7h,02d25dd84d9c30e25h,050acd20741096261h,08fa1f46efe4e68c7h,032cf0db48fb5c459h,0884ab472b6b80e08h,077df6cf7892c195bh,069a4bf9712a24758h
 dq 0fbb3624dd784e117h,0fa5086b5809e1711h,0c5c9ada495324df8h,0b025f89163718db6h,07090df6ff3f441f8h,021b295072e105990h,0394cae942a431436h,0aba01dd045c4277eh
 dq 09041600a5f4286c4h,0eb33bed070bc97a6h,0dbeede55ca7eddcfh,0974dc3520966fac3h,032d6a8a72a3d93aah,056830c5a5fdb0b87h,032ff418346445effh,0b7cfc8cea25730dbh
 dq 0c964674902588540h,0f606d035fb9fddbdh,04cafe6be4f619768h,0c07f229e8735f687h,0d1c28ddd46499357h,0d7643e5d75778da7h,0f9dad089501c84dbh,0f3fde352be5ba334h
 dq 0c7d7cc98a0958a08h,01646cb648d55d4a4h,0f1c73d47a24b1f9bh,06200359a70fb3edeh,07626f8dcce30a330h,0c3ebf1a29f3c2493h,06b962915603f63ffh,0361d33d42c2aa7dfh
 dq 0c7a22f8d324a0ce3h,02360f821db97787fh,090fafaad4952ed5dh,07fa06950c1fac1d5h,0bc122d7667d35d66h,017d81d8cc0a9e3aah,0e5775ac5cd359a41h,03c74d4c829b89852h
 dq 086ee0ec00cb6d3c7h,023649e75607e0f9fh,05410455924bf23b9h,053af46a2a94ff64eh,0b8a45af1f83a9cc2h,02586a414836d355eh,0fc984e4a656197e9h,06a33ce4c7d5540fch
 dq 073260785894e11f2h,0301fd3b977b50c45h,085b6120e0899488ah,0d3e4d63b02820742h,0f23116329ffbc57ah,0891f09c9fecf81e8h,044f2989c25a261cch,029541bf4e577bc4eh
 dq 080fe13a8b7b1511dh,07bbf6665853581e9h,0c45942329bd368b1h,0a4afb88eae8d6662h,042d62856da2e73ffh,0f77873d0fe27fd4ah,0a4af4ead365ddb3dh,036568b2eb6469834h
 dq 0dd2ce55daf0a26a1h,0721ca2421591535ah,0ebcc2c83cafba6c8h,03198f70319078588h,0766c74fdfca79457h,01632b1a35f95a070h,0d4b09371408745ffh,0420bf7c879827bach
 dq 0de4493e16f60640bh,063988280ecaedb0ch,059003a8de81f493dh,0c9a57298f0fd2bebh,0f1f2c3bd99d62fa7h,083b0b0bb2c096f6eh,0900d9884f8397284h,061404cae8897ca9ch
 dq 000487ed993abc045h,0637001c9d4daa344h,0192e1c524960fe19h,0f31205f6b925bf21h,0b2636665c6b713f5h,05f49d88b14669678h,041bf9aa09d81c82bh,07d5f57da84841916h
 dq 0a9f5f15eb561ba11h,0ca8e42eaef3eec01h,0100544d5d6138f1ah,01a185f420b1be5ebh,0064e995725b155fdh,030e84e8ea8f06175h,03107a11521a50ea8h,0492c15c17703efa6h
 dq 05d718604b8c8a125h,0acd0c9c126f4ba34h,080f450865be6ac84h,0dec28e393d2bbfa4h,0b0caf65ac3e96933h,0b44b1af855564de6h,0539cbacf516f2b67h,02405a51e596437b0h
 dq 037c5a01c6dbedf8ch,0f0bb0164e091daf6h,081d7569b89a527dah,0a494fda50bcefb14h,0e87444c13d3f4c6ah,05965ad328ee99c66h,01214ada39e672021h,0283510d2024141d6h
 dq 0614b1019d2f8234dh,06cf414b881f4f272h,06adc8260abcef679h,05f3a0b1675fa6054h,0babf4572959ee0f5h,0dc6caae0fee93596h,060b43a3925dda546h,0c1df775f62f18ff2h
 dq 01af06d9f5b5a50eah,05fc2ade002d87ca8h,03200a78d7095f1ffh,01c1730f7d6373c1eh,0123e9dc4d2203872h,0d135ccd057e1f86dh
 db 061h
 db 0dah
 db 018h
 db 0e2h

else
 dq 0213be2498c7a0700h,092dc03ea320fdb54h,0e2b40b205f137e0dh,0897ba3c8e2d17912h,08222c1cf5a486e2fh,011247f310c931afbh,0f3e54189e85e3eb5h,0a30fdfe488895595h
 dq 0983f3d137229d4ddh,0a4b14159a80b5aa5h,0fe39897b63b53aedh,037a980a655f80b61h,0dc504d531d2f2ef4h,013a3f09ddc81009fh,0b55b93fae9f37867h,08ed926844420d0ech
 dq 086e44187540fcaabh,06f45de449070d959h,0dd17e04ebd0eba2ah,0c144d44f843b4f84h,0d5c7ebedc706f326h,0672034402cc5eea8h,091f8090cdc46f217h,0616c195d7eef32bah
 dq 0f79f2d1192b89326h,006a45097285b93d3h,062564eb5107e1ad5h,02ccb56b074965331h,06c868b6c009cc725h,038b931a83542ceb5h,02d9c8cf2936ae6e7h,090882beac5673000h
 dq 08fcaf4e83a8a4d6eh,071f1c2bfe190b409h,0d9bcaa6bd6b30232h,02238e941262e5363h,05fbd6c284ec7a14fh,04c072da4d46c76a2h,0063faf1d10a43ed9h,0fe6c3d38d81d5dc7h
 dq 0762c6923a13c56eeh,00e6ff4bc04a502eeh,04029d98e2de3b3ebh,0d45a0477ce4e705ch,0b28d48fadaa13e5ah,05e21ab662461c2a1h,043db84cfcb9ca899h,0ea942c9e24603357h
 dq 02e04236427fb043dh,0e1f627ee6bf13a6eh,0c36050819d2b36f7h,04b34784247d433e0h,0bd6ae17a2f25c033h,0536805fc45b548d3h,0dac92dbcb0c1c03ch,0758ed73a74dbfb9eh
 dq 0b3d1af6f389dbd8eh,09d3c5e1a2f1bdaaeh,027d00df5d40448d5h,03ae90b13179caef6h,06e3f23a082947658h,05069858ef91886c8h,09dd8836963735dd8h,0aae1e6c1e9271e1bh
 dq 0f307c9c7ccb9bd6ch,0a89d0bd6a18a8f77h,07ee57f9d215cd23ah,0b01cc808afbb04feh,05a38620474c58cc2h,02f41c3fbdafa4e0fh,0c516f338bec0cac9h,01a9925195fae2c89h
 dq 0c4de52fdd0c935d4h,0551653ed6f6f6632h,0c7edcebbd2f9e7a8h,0e4da9b79c3dbadb8h,0ce506b15d9ef6387h,0ea86d51082682cc9h,02d6a2c1efad73f83h,078673acbfc5cef14h
 dq 0c4214a6830e5805ch,074f7fc707f5a025fh,0f822edd97f8612a9h,0cc196d36b51132f6h,0e831cf27715df2cdh,03babb33087882758h,0b66e76bbcec08e73h,029046a032bd22ebch
 dq 0efb6bfc1d296872dh,0c5849abf52563b2eh,043971412aa91feb8h,0441f4bdb4e23c10fh,02db2a9cdaa1721efh,01866f3c1b41cd756h,088276621258444d3h,0770089a42084e0c9h
 dq 0d14640561f0bae59h,0f211a56a7d56e2e4h,03aa39c4bd3cad27bh,0491850546ef2a19bh,0a37ada5607cd266eh,03b430f38b4e71dd8h,0729fcd6a04f627dfh,0a41e558f2bdd406ah
 dq 0a23e406b2f4436c3h,08075a44bc92c8b23h,0dbd8c5fb7afa2512h,0e0f348c9d9f42818h,0f82f74c64d7ef3fah,0165a2cf845c7f78eh,0a2ee925bff5b3be9h,0e1ef52610822bf72h
 dq 0d52041807f23d3fch,0e332349e3f41806ah,0f9e70530d7b81fceh,0c384e28c776b1a6ah,002eb1769d856ab06h,0fb74b84fe49d30c6h,00398333116c4bfa8h,0782125a5fd393fe8h
 dq 0e95cbef81e851726h,0dd9c9e0b68e0cbe6h,0ebc1189f6dd9b936h,0a9e29558f00c9801h,077fe082fab45c75ah,0c62a7209245fac48h,06632bace224a2020h,0ba2476cb604e8662h
 dq 0a8c04f8e97842737h,0a5f721f677fa844eh,0d1a0351534a72dc9h,0072cb332c387b6a3h,0c6cdc9be8bd83457h,040ae67a6f5e8c515h,0e5303f45b3773876h,0c8f379a859e53dd5h
 dq 095ff8e494e930cech,07e8343632ce26a87h,0da10084823a17856h,0e96643d83f4af69dh,0d87c70a304b15e05h,0a4c2ec349e2829cch,063a447475fc6cbafh,0a203c3ac4844aa37h
 dq 0cec5aeca8f8ca38ah,00acc9b58bd46821fh,04624819a6a367754h,0e19c44846d92bad4h,085a6790796420669h,0b7fe785b67748c1ah,02e80e28e314dad77h,0664ce67110a314e0h
 dq 06461398632cca3f7h,0ad88cc8867dd1851h,08482eedbe20572b2h,0995cae4138aa4d7eh,0d26abb5dd8b951dbh,0d16e6b1a9094bbaah,0d922c314ba216effh,065c2ecfcf2305451h
 dq 0898395a7c8166c8ch,0eecd8e9e62d587ech,0bb6fe2728ebacfafh,06d1b59ff1c0656d5h,0da0868f7dbb0a439h,04087c0825e835bc5h,09c251072ce47562ah,002e1843fd0d442d5h
 dq 0f284859171fc9bbbh,0832aa1a7f0041780h,03117c515109844bch,03407b079dd4333adh,08465749ad24b443dh,026970fe71ca2ad7ah,0fa2ff7a76cca9876h,0bd5b7aeecf3c3b20h
 dq 02b8853a803470da7h,089c6c367e9a4827ch,04d4b1add4b3a969eh,099ba7a576119b376h,0036ff0a3cf921e28h,014f3508062b4deb4h,03c7732e0a08880e3h,0a62ed155d3fc02d4h
 dq 0820fb0e8ff8f0a3ch,01387fcaa9d1a5e2eh,0aff7efc35bce9039h,0d6ad88e0b8e48c33h,09bbf9087765d14dch,00dc25f4d8bcb6f4dh,06199e561ef61e8ceh,01d26705be4d704e0h
 dq 042d005925a7bdbeeh,0cf8a216758ed4a79h,0ac61b318490a004eh,09d003f640a26df1ah,0fd7d72d138b216b8h,054b579a0967069f5h,025a36e9ae3f3b180h,02f9c0e3ac3b3154eh
 dq 03288362fa970bb47h,0f0a8c10f254bfc04h,08e9aa604e1c8577ah,0e246173e3922a71ch,0db6f969e4e00776dh,0ae072fa691925abeh,0ef78bcdb0c882439h,03eff51aceb5a4623h
 dq 0a6ac5994b570dc31h,0151cb23efd428eb2h,06687f018cac858a6h,06908d18eef288e0eh,073b7f84aae251d35h,0b8983901eab699e9h,099c47dc9ec83fbd2h,0f842967caef56d53h
 dq 0bcf00d93c82b0308h,0cdcb8cccd8a2d0a8h,0123dc9d58d31c2c8h,0f661d5a3ba2c80f8h,045fe23a83d067086h,0ec709a7379e0e81ch,0e87855ecf6b49b58h,0682e124624fd1e18h
 dq 0474bf3eeb7891995h,08737fb4a0706df79h,05242ae42a03475f2h,0c2c9089694351b95h,017e9557fde69a6ebh,079f47c480397f320h,02e89e4303f1976dch,06ca34702df894f4bh
 dq 05f5dba3e03cb35e5h,0d4ca4667fdf2d8efh,06d80aa829550af5bh,03dbb19950efa0f3ah,0a843328e3e7a6280h,06456ee245dd5190bh,0d3e70e5d0e20ca54h,0f876a461b650419fh
 dq 0c35605b234246a3ch,0d2a180c41fd22956h,07dd8b5dc6c6f99ach,0702718404f491a14h,0b03d72e30c01f9f3h,0f1b8f08d09249149h,0b26ab288b4d3e20ah,0d11c8ef0fcdf9b3ch
 dq 09a31215b11a6efd0h,0641d4d070223e914h,0948d7b4887ebde4bh,0b39336a0f28592bdh,0d6d5fd46d51a5dd8h,0af04278e4d124a95h,0a6580e6e5a9a9cc7h,038b88b886de010bch
 dq 05eab126dc5d651ddh,0e80d06c4ba0a4464h,04f5dfbe66811dc22h,01b877799891ba215h,03a435ceffe78c361h,034288273cb4b74c7h,090664062dec7e21bh,0ba0ecc2d2cccedd1h
 dq 044ccb7f11877cb1bh,015cd82bb6369e7feh,08ecea05e74c2f513h,0990257633ad08924h,0b41cb05239f60c83h,09b1500489c69d686h,0fc4a94ff812560aeh,0369529ad3b6b4722h
 dq 0fea82009f0998cc6h,09c6c6f6fada805e2h,0de7af910d8889e7bh,0566d2b231526249bh,00e229048c1de7b5ch,01a01e50f1d65d94fh,022c0f2aca1022a0ch,0e5bf81eb20c04f5dh
 dq 032530f212a30a8adh,0acb29bb2308ec975h,02b074875b0122af8h,01106b5e489a0fbcbh,078bf0731572e6933h,0e651cde146e932d5h,0ad5cf44fee3cbb7dh,03a56f4c87d382164h
 dq 014acc2f8d6242d59h,05b5901ce6c02f375h,07d911ef63db71df0h,04c13754c28c4df63h,0a67b751f1a6535d7h,016d7d105b51ad333h,02ea877bf8c884cd9h,038e61c8b7faca767h
 dq 06982be6b498673ebh,03853c33b72300d03h,0344c886fcb2df1cch,09f2e146bf8f0fe67h,03636ae31e3d6ad6ah,03b39a7a8b7b9ee16h,0bb2eb7dfe203bf81h,0fdc107d95bfda17ch
 dq 07752bbf3d8875e3ch,0ef160a348f8a2088h,08953261f0487ecech,07d14f96abe1e8a09h,01b4b22084904f1a4h,08e06f3db8e2f6f72h,08bf3d61abb8d029dh,013fdc9163eb15220h
 dq 04bf329afd60925d6h,0b72468d43abd1739h,0003ca9bcb4204a00h,048bc442eb8ff52ech,0ac96363957796116h,0df021dadacd9580eh,08e1b5b60d727d168h,0f52a8623381c2b7ah
 dq 0f033fd89a48ab2d5h,05fe20e91c91b24d4h,073858480385d1de4h,03a2ed40378e80e69h,09173d54c3d9470d0h,05947c2ed1264fdbfh,0484e8dd4c3e3026dh,0074599a7ed426b6ah
 dq 099dd9fce83cedd41h,06f453cbb6b93811eh,0d19ebe94200e014bh,0e09c44341a0e0229h,045435f7f09e2c009h,0ba19b0fdb8eec5f5h,0e3ca759a7c4119e5h,0b858be9d9eba88f2h
 dq 0b60b4286e382c314h,0f1e6c8b1ab7bcc69h,0cffe005781e68a50h,048123066b2388a4eh,085cf9fee3b75b33bh,02249a51ac0705412h,0be1801a105599442h,053cef3daa71eb698h
 dq 0dc391f8eaa6d4b1bh,073a9e5ace919a21ah,0df9694dce228fe48h,01a87399efc82f89ch,0cc977bc281a141b9h,0221ef2aaf7d660cbh,0a4b1088a8952a109h,0a1c6b3ebd3a9655fh
 dq 09311b5843fd627cbh,08d74feee7024a8ffh,08abc4730031db7a7h,01ae3226e9afe35d4h,02fd9f41eecc496a8h,01f3989ceb9361108h,093fa4d16d34171cch,05d6f8cf596bdf493h
 dq 06b6bd3e956855975h,04b64133806218c30h,02af245466b40f59dh,0b4abab5535084f9ah,04147fd29d10a42beh,063dc3cad7a485fddh,02bd76151c5199244h,0166aa1b5db84e457h
 dq 00d8f27aeae374d97h,04627fc85bbac60bdh,028bd1a939a50c5c7h,08df2e831a6e227d9h,03b184ef18bdd239dh,0c1f9f41cebef67e7h,08b4cb2213dbb6f71h,0290ace4773ce8739h
 dq 068f9fffc6a77a8deh,06a07898c7b69be71h,08f801f8e4c6cf411h,0b8c4647914b7fafch,09c468224e4e30609h,07728128fd8b8f23ch,0d28a91a5d8404298h,02724d704acca2df1h
 dq 0a5b31f001f53c6fah,0bdf76adcedcf4720h,02d78bc667dfa06f1h,03e658c79f26f75f3h,09ce696d6d7149625h,0bc6bfe23dfaa0546h,097da4d22954ba5b3h,00925192417eff19ch
 dq 047a02d1f1fe84514h,0c070cf0442af7cb3h,09405f4b267b574c4h,030b146dcf7b15a44h,0ad1cb182a79b0ef7h,06286e0117aac96ech,05f69c07863be018ah,0e9f40a1150bc56b5h
 dq 00379b7440767a57eh,07c8e759c616a8272h,0339f3f7c5b00a2b7h,0929bdb190235b5e8h,0507971dcb9231cedh,0782ed276c1f9b139h,0aa941917cd0b3851h,0fdccacf8f58556afh
 dq 0fb97cdd1e9ba328dh,0335b7e05a7f13374h,0a6782f20b272d0d8h,0358d504dd4ad09c6h,044ead34de9dde699h,08ad78be646999058h,07eb24c6505d6bcaah,04b15b1874d0448b1h
 dq 0893fefcbb73a0c3dh,03ce1812636c8d7d5h,0fa818a8fa0550c1ch,0f986df1a4add8770h,081c848b4aa660218h,0e5d7fc1396ac8fb9h,03ec4e97ae9e96271h,05f0209f699114a77h
 dq 07aac33797505c31bh,0be649406a28e1b57h,076f8d496d1b2a4aah,086c6f6a8d9ea7415h,0cdc7482eebf6b2a9h,0016fa5bcb8f82f78h,04d27125fbd9b6776h,04d703636a5c30f66h
 dq 0d03e165f47132067h,00725f674b878a56dh,00ba3b51249701a45h,0fb24191b7750c4fbh,023b1b5f72d8fa714h,0d48925a9174aecd2h,0c0b73666644212f1h,0531df672525a10afh
 dq 0d3c003a155ebff1ch,0646763b4c046c1ach,01a6b0b3690eeb077h,0e6294b5243bb806bh,0689630e845f0d448h,0216f6d5f87d8283ah,08d489df5301a39d3h,09a9e7cd436a839f0h
 dq 06846d8e55ed972bdh,0bac9f04c40da46c3h,0c47ecf50617730d7h,0bfb3bd7d14e06794h,03070d84708a7f663h,0054550b25a29f7d3h,0dad4fce8621d1a69h,07925a7dd50172c5fh
 dq 0ce9b3aef1610bd0eh,03b1dc28c1adb55c0h,0732506a090fa1450h,066432cd3b9433fd6h,003d045b4a6d8b7e7h,05778358ccbf6be61h,03e4723343cb1b55eh,086a58a66f8f8ee10h
 dq 0e4f3399b1df34a0fh,00e3179ca2cec6947h,0c733d94ac6bf0fceh,07ab0fdd75b133fafh,0330abcc4c758a243h,029f77b073fa07081h,05257243c63ca2516h,0ce034adc261e1b54h
 dq 0826dc2e2423ad9f9h,09eae056c17f8bbc1h,036a9858c54d4e27ch,0bb589c8c0e087fffh,099a64519dc7dea3eh,030de9a5f4c0cc39ah,08dcc81e2d008984bh,09f76b7196db92a34h
 dq 063107730c59988d3h,04977342a035424f7h,030d13ee7af5effa7h,042f9e94bf9fccde2h,0c5fc1d72620c530fh,0e60c053fe9d0637ch,03534d05626c7af64h,0c5c5c64f8d8e1286h
 dq 0f87a9ccf83c7c29ch,0c2d8aa28f062f307h,0e05084f1974b9767h,09126fa8ed92328e3h,082fa8f35038a84cch,0ede9005d2ea47942h,0634bdb8ff708793ch,0786efd4b5c7a6f75h
 dq 02c5f9e409e5fec64h,0dc0958b735818267h,0e8bc4432056d9455h,0e3895ad398839956h,0b73bda516993ada8h,0e960db824761a007h,0ba29462f81728177h,0865753c6a4275b2dh
 dq 0b784bfbe480685deh,014193cb9d670d10ch,0239bf87bfc83a080h,0c76004472a136ca0h,05e804bcce39e1b8ah,0896dd8851d37f6dch,06f2a56dc065cbdeeh,0a7a1f0acdebb580dh
 dq 0a403f4b3579049cbh,0089339a500cbc879h,0d05e3a7741a40519h,0c7424cc0128e7ea5h,082016229e02a642ch,08a3af643e5b1cf2ah,0636329ad57f84700h,0ee230aa2784307f6h
 dq 0aab14d1602e83b3dh,0c946732d0223b7d4h,09b54f8090b93d626h,05fb2fb6e8806762dh,0b80ea8bd9ead1307h,0ed875234931d5eeah,03d5fa0ba21a586dfh,0746c1f8fadb530dah
 dq 019eda41dc19ad7ddh,00565aef6a4fb5725h,06cb1117be77ddd17h,06cef509b06e27a66h,0f5efe95888979098h,0c2763904a15b70bah,0ce8854e2c8dc2112h,0e32d9df4d0a534d5h
 dq 0e2d2953934ba6360h,037aea0d4232377a1h,01f08e64465b38791h,052330af6f0274c82h,0553f1f4b203391d0h,02f611a6ed47cca02h,0b4c853ff28a1d333h,037b499e2f1267745h
 dq 06fe0d0c8a244f215h,0c7d69e7ff26cc696h,0ccc588f2f746c52eh,0283ab5661aa3eb26h,09974187f2c8f94ach,044c83bce9c1c56f6h,017ff82e17a36f347h,0e7dea975a8deca08h
 dq 0aead6b47e6db83adh,0956ed2e739543496h,0009fb4328620f3f5h,01cb5afeaaf141d36h,0cf54a51073474cd7h,04ba552445db2993ch,0981c8ecd92f91bc4h,07f0615d53d53e9e9h
 dq 05962ff315f7e3ccch,02a393b48569cb80dh,001f5040f6a242f74h,03d05ce76e278da65h,02a2187cd520fe526h,06522252f2f381c8dh,0fed8e54a576912a2h,069c0a2755f69a800h
 dq 0b04a17066bef28eah,0b9f8d48324d6df67h,08c24909ae1159dc6h,094a2f5aa7fa27a30h,0f33770aa16592873h,04db2b1991b1c1626h,073fd70ef9147676ch,0230ec490c26341a9h
 dq 056e3f32fd7365ed0h,088ff629443669172h,06907991460d3cf86h,06e3f9a0743d483dfh,02e7f42b435b68c74h,06d593dff144d2069h,0bd142d4fc55103c7h,04f3cd207dfd78274h
 dq 0df65ec723b450b36h,0aacc9e0bc30c5485h,0c7c0018292422670h,08ffa0d3e42582341h,07cd980d0a69fb739h,0e824879ef74cb412h,06212241479245e73h,01aef8f5174b8014fh
 dq 0ef6494a5a0964df9h,08a1b176d3468b22ah,0cd2515ae6bfd3e76h,01e7c4ab002631446h,001af24aba30e7608h,008324ce09d1e4086h,0adb62745545c4f07h,0aeb62631b94fef37h
 dq 0f056ab918c3d85e1h,00cf126659d9b4ac8h,07ce2244974781367h,0639a345a20e108f4h,0dd3a603a95684cadh,0ebf7a48dc2b81256h,0abc81cec5d44654fh,0a140a40f7b6ebbe7h
 dq 0bbdc5cc349638ff8h,064bf3376af708111h,06a30839ba217239bh,02c5a7eca0a238b02h,06a46736146f7e923h,065b965ced6c8e13bh,0a9a3f8b168401945h,053500f6023066db1h
 dq 0f24a120f5a068275h,01eb6784ee5d258bch,041f0c9d6bbd14048h,0678f34a7636be587h,02e43fbcbbfe325b1h,0b1ac6451524a0598h,00d2bac7a998cf498h,047ae1caddb478af5h
 dq 0cb0980722660a4c1h,09d1d11108853cdebh,0761ae4165e19b9f2h,0a5d35419b88c4146h,04587712cf997e79ah,0ebb5f19adca60c28h,003791661b8e43ccch,02ea18295f3c56008h
 dq 0aade8aae4358c8feh,0967b55a519cdeb07h,029889ddd682a9e9eh,0371221badeb895c1h,0e4a8332785f3862eh,0b087a46c6d9484e1h,0f5e6023ed00b3395h,0a66689ff236960b4h
 dq 07eaeff297818b5cfh,0a765f1326c97907ch,0aecee5096b886720h,03663c4726fc059c8h,00a8972a7e31f6938h,0e6a92df94df3e034h,0b270a90927852b6bh,08a2e26242c160166h
 dq 0fc8e690ac1d12e91h,0a2295b19f6fc4029h,005ee44dd396e17d7h,0de6d4a0acb85c5a4h,0650c9665d281761ch,0c9b6651289d6d9e7h,058909253621a162ah,018e33074db9e633ah
 dq 081508a8097eae35eh,00a776e08b6f3bb34h,0f0ee53dae98ad1a9h,09775ae643f5dd506h,03407aeac3c339270h,05446103f58dc7f87h,047721a50cb5af8fah,0354a93eb78a6a3f4h
 dq 0c267688e0d787b23h,01a19eecbb438e24fh,09deaf09846feb551h,0d7564395029456d5h,0de0b499de0493c7ah,01d08739df4bb2a5ah,08de96ce170ed4830h,0ae0bf0a13ca7c5c4h
 dq 00051772731b41f2ah,0c6d7daeaae9943a7h,07b897fb28cdfc224h,0a197b15ae9b915d7h,05ffa6a7f90d3ccd9h,05ded8fc445ddea0fh,0efbecc5c5710c469h,03cf1e8b261e9a8edh
 dq 06860708f0e61b18eh,0061ac67900f270d0h,04df199ca78ca4344h,0b4aaa481ce81bf42h,0a9b2f8f22e8dc977h,0369ed5eda3c1ef38h,05e6520ade45e6f62h,02cd91f22495f2494h
 dq 0f52790b2c2ff9637h,0d97cd727aa885212h,0c56eb321ea82f70fh,0fdcd83ff46b263f6h,0850fe62fb40d5877h,04e9fca7e10f2b8c9h,0a70f3efc290981dfh,0a42c7831b24885deh
 dq 0cd1ffcdf07248210h,0cc4273b2e50579c4h,0feba4b1ec774e6a2h,0f88c8d5fa7fe4f1bh,0bd67d800d0c9c91fh,0b268ced32507189ch,0471fbba4f919c429h,02487fedd4ecfb1a3h
 dq 03128dcea0d37fd23h,04afac7105d9b145fh,032dfc48e3e4f9ef5h,030da8c2b81eb9b59h,0c4940cf703ab0f10h,01fc79eca62371fceh,05af45433d6c472afh,069d693d9e93eaec4h
 dq 0a53e4cf77b4ccbb5h,05aed7595868245e8h,01e9ee6a586e3b37eh,0a81a721a7d1c93a8h,0d08cb08eef16488eh,0413e3b39fd0d5baah,0eb668a9246941bb3h,0d3c61f5fc75cc976h
 dq 0b9ad52b87216938ah,0eeecbd243fd080aah,092b98753f255aadah,009abebdf625cc976h,0a2ac6fef77ccde53h,0149b46c9afd22866h,02a5de27ba0b98f46h,084583bc5e9cb23d9h
 dq 08edcc1c2a1bf4741h,0dacc841917cf14aah,0fc2da995fdf7877ch,06528b1424a613b36h,0f4744e7e051969a9h,0889d536a3f626c96h,0d9d053090edb3f3dh,09ceec803f681c8c0h
 dq 0cbc13b5b7b72b6efh,0a8cbb53e9e2c7e16h,00eedca6827dc292bh,061ea11b52c243af3h,00e102fdd1187b09ch,0d775b53814cb7ca9h,09771b10776d899c6h,018e19380d47e993eh
 dq 0722d4ced9193a53eh,08dd6f0c7292f7de2h,073b43c496f32c937h,0899cf9aa25bc55e9h,04f4078a2f595b2a9h,0a2e5a9bf3abbdb7bh,0932c095283b2d6b5h,00e31502e5df7c2c5h
 dq 0b7ee674cc30736e4h,004bf1087fd2528bbh,0ce0b894c3bada6a7h,0544a65de04e0fd42h,04a9e4a8476b2c3c2h,07a672f74ea198339h,01e75c4ccb6d96bdfh,07c2f3275e7e2ee7dh
 dq 0143198c77c721cf5h,0599d519e10a8fd83h,0e60a64a97752d401h,0831caabd4c07340eh,047aa4fdde98678ebh,0e85968eab1073158h,0efd6908cfbabc91fh,0859f23ccaae3b977h
 dq 0bc7454e52be7d400h,0f310b3214b0ee624h,06b0605ac84ad9a4dh,0f33f50d371097dceh,0a173f337ec489c0ch,01f789b498a7a2265h,0bdc7b768d0782ff0h,0b136d3343a664a5fh
 dq 0ed94af1d86215a0eh,0d3788e0d5c501924h,0bec16a44612564a1h,05feab17a96047e83h,0e7ce1c0818ce1239h,04c323778960567f1h,0484742e6f08ccd5ch,0395a02ab76702493h
 dq 01b2c55a45a71a9b9h,06df9aee69f291419h,02bffc21e6807c0bfh,013c6085d71c36f30h,00a43647efff7c450h,086208a5518d18affh,03b02fda3bab458deh,058c8a185ac319db3h
 dq 0021c1c48253a63d0h,039944308e40cdc54h,0ad8918641f93185dh,0909468c53c55c5d8h,03ea9ec4a66a649c9h,07115b3fc044e6046h,01429bb517a9f082fh,0a7699d3465e6812bh
 dq 0c443110ff6b52b47h,0d4b0a671d7edddc2h,01b388bce6489d449h,0bb9588ab18729addh,09b645be29456762bh,0dd90a485af5cd60ch,064541fbea840eb91h,0291f95cc312772fbh
 dq 09f77696b718ad4ffh,0bfa1ece3aed94af4h,0c82bfa24d6c1ae65h,03dcec1593688e5a1h,0390e3dae788e1c77h,07baeccdc9520fa90h,0ef1c710e5a5de448h,0450b174bfa9a3677h
 dq 03c0bbd0bc3642cd1h,0cad34f4691b1153dh,00b90e8e334580347h,0fa2d5a95a072787bh,0113dd48404cd162fh,03a6c560fdff8d800h,02cd9bc7c3a35f176h,07c97e8f8aed9b7efh
 dq 0e55791ac51b44ff9h,0f86bb1f399c88b33h,0747817ff9aa63896h,0f141b89c6d842fd9h,0654e16cba5852058h,0522dc33b1c5d0966h,044e809d93776fe16h,0db4e7d0e3522b9d0h
 dq 09366047b4bc5c9bdh,06c464b65722cb492h
 db 000h

endif
packedEnd label byte
.code

end

