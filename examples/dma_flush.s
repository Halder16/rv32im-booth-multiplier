// expect x10 0
// expect x5 2
// expect x6 111
// expect x7 222
// expect x8 333
// expect x9 444

// put 4 words at 256 (one line)
addi x2 x0 111
addi x3 x0 222
addi x4 x0 333
addi x5 x0 444
sw x2 256(x0)
sw x3 260(x0)
sw x4 264(x0)
sw x5 268(x0)

// the CPU also has an old copy of the destination in its cache
lw x10 576(x0)

// copy 1 line from 256 to 576
addi x1 x0 1
slli x1 x1 19

// flush the cache
sw x0 32(x1)

addi x2 x0 256
addi x3 x0 576
addi x4 x0 1
sw x2 0(x1)
sw x3 4(x1)
sw x4 8(x1)
sw x4 12(x1)

// wait until the done bit in STATUS is 1
lw x5 16(x1)
addi x0 x0 0
andi x5 x5 2
beq x5 x0 -3

// the CPU reads the copy
lw x6 576(x0)
lw x7 580(x0)
lw x8 584(x0)
lw x9 588(x0)