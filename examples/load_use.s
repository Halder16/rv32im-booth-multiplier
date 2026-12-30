// expect x6 42
// expect x7 84

addi x5 x0 42
sw x5 256(x0)
lw x6 256(x0)
add x7 x6 x6