// expect x5 100
// expect x6 200
// expect x7 5
// expect x9 0
addi x1 x0 1
slli x1 x1 19
addi x2 x0 100
addi x3 x0 200
addi x4 x0 5
sw x2 0(x1)
sw x3 4(x1)
sw x4 8(x1)
lw x5 0(x1)
lw x6 4(x1)
lw x7 8(x1)
sw x3 12(x1)
lw x9 12(x1)