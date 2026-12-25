// VMware absolute pointer, adapted from TinkerOS fe68fde1 (Unlicense).
//
// https://wiki.osdev.org/VMware_tools

#define VMWARE_MAGIC 0x564D5868
#define VMWARE_PORT 0x5658

#define CMD_GETVERSION 10

#define CMD_ABSPOINTER_DATA 39
#define CMD_ABSPOINTER_STATUS 40
#define CMD_ABSPOINTER_COMMAND 41

#define ABSPOINTER_ENABLE 0x45414552
#define ABSPOINTER_RELATIVE 0xF5
#define ABSPOINTER_ABSOLUTE 0x53424152

U0 VMWSend(CRAXRBCRCXRDX* cmd)
{
    U32 reg RAX rax = cmd->rax(U32);
    U32 reg RBX rbx = cmd->rbx(U32);
    U32 reg RCX rcx = cmd->rcx(U32);
    U32 reg RDX rdx = cmd->rdx(U32);

    // Unused, but QEMU clobbers them
    U32 reg RSI rsi;
    U32 reg RDI rdi;
    no_warn rsi,rdi;

    rax = VMWARE_MAGIC;
    rdx = VMWARE_PORT;
    asm {
        IN EAX, DX
    }

    cmd->rax = rax(U32);
    cmd->rbx = rbx(U32);
    cmd->rcx = rcx(U32);
    cmd->rdx = rdx(U32);
}

Bool VMWCheck()
{
    CRAXRBCRCXRDX cmd;
    MemSet(&cmd, 0, sizeof(cmd));
    CPUId(0x40000000, &cmd);
    if (cmd.rbx(U32) != 0x61774D56 || cmd.rcx(U32) != 0x4D566572 ||
        cmd.rdx(U32) != 0x65726177)
        return FALSE;
    cmd.rbx = ~VMWARE_MAGIC;
    cmd.rcx = CMD_GETVERSION;
    VMWSend(&cmd);
    if (cmd.rbx != VMWARE_MAGIC || cmd.rax == 0xFFFFFFFF) {
        return FALSE;
    }
    return TRUE;
}

U0 VMWMsAbsDisable()
{
    CRAXRBCRCXRDX cmd;
    MemSet(&cmd, 0, sizeof(cmd));

    cmd.rbx = ABSPOINTER_RELATIVE;
    cmd.rcx = CMD_ABSPOINTER_COMMAND;
    VMWSend(&cmd);
}


U0 VMWMsAbsEnable()
{
    CRAXRBCRCXRDX cmd;
    MemSet(&cmd, 0, sizeof(cmd));

    cmd.rbx = ABSPOINTER_ENABLE;
    cmd.rcx = CMD_ABSPOINTER_COMMAND;
    VMWSend(&cmd);

    cmd.rbx = 0;
    cmd.rcx = CMD_ABSPOINTER_STATUS;
    VMWSend(&cmd);

    cmd.rbx = 1;
    cmd.rcx = CMD_ABSPOINTER_DATA;
    VMWSend(&cmd);

    cmd.rbx = ABSPOINTER_ABSOLUTE;
    cmd.rcx = CMD_ABSPOINTER_COMMAND;
    VMWSend(&cmd);
}

interrupt U0 IRQMsVM()
{
  CLD
  OutU8(0xA0,0x20);
  OutU8(0x20,0x20);
  InU8(KBD_PORT);

  I64 x,y,z;
  Bool lb,rb;

  CRAXRBCRCXRDX cmd;
    MemSet(&cmd, 0, sizeof(cmd));

  cmd.rbx = 0;
  cmd.rcx = CMD_ABSPOINTER_STATUS;
  VMWSend(&cmd);
  if ((cmd.rax & 0xFFFF) < 4)
    return;

  cmd.rbx = 4;
  cmd.rcx = CMD_ABSPOINTER_DATA;
  VMWSend(&cmd);

  x=cmd.rbx(U16)*(GR_WIDTH - 1)/0xffff;
  y=cmd.rcx(U16)*(GR_HEIGHT - 1)/0xffff;
  z=cmd.rdx.i8[0];
  rb=cmd.rax&0x10==0x10;
  lb=cmd.rax&0x20==0x20;

  MsSet(x, y, ms.pos.z+z,lb,rb);

}

// Stock PS/2 handler, saved so games that need relative motion get it back.
U8 *vmw_ms_stock_irq = NULL;
Bool vmw_ms_abs = FALSE;

U0 VMWMsInit()
{
    U8 *saved;
    if (!VMWCheck) {
        return;
    }
    if (!vmw_ms_stock_irq) {
        saved = FramePtr("VMW_MS_STOCK_IRQ", adam_task);
        if (saved)
            vmw_ms_stock_irq = saved;
        else {
            vmw_ms_stock_irq = IntEntryGet(0x2C);
            FramePtrAdd("VMW_MS_STOCK_IRQ", vmw_ms_stock_irq, adam_task);
        }
    }
    if (vmw_ms_abs)
        return;
    RelicBootLog("VMware absolute pointer enabled");
    PUSHFD
    CLI
    VMWMsAbsEnable;
    IntEntrySet(0x2C,&IRQMsVM);
    POPFD
    ms_hard.installed = TRUE;
    ms_hard.irqs_working = TRUE;
    vmw_ms_abs = TRUE;
}

// Mouse-look needs endless relative motion. Absolute positions stop at the
// window edge, and DOOM's recentring through ms.offset fed back into MsSet.
U0 VMWMsRelative()
{
    if (!vmw_ms_abs || !vmw_ms_stock_irq)
        return;
    VMWMsAbsDisable;
    IntEntrySet(0x2C,vmw_ms_stock_irq);
    FifoU8Flush(ms_hard.fifo);
    FifoU8Flush(ms_hard.fifo2);
    vmw_ms_abs = FALSE;
}

U0 VMWMsAbsolute()
{
    if (vmw_ms_abs || !vmw_ms_stock_irq)
        return;
    ms.offset.x = ms.offset.y = 0;
    VMWMsAbsEnable;
    IntEntrySet(0x2C,&IRQMsVM);
    vmw_ms_abs = TRUE;
}

