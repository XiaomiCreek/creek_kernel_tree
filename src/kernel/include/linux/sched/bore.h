#ifndef _KERNEL_SCHED_BORE_H
#define _KERNEL_SCHED_BORE_H

#include <linux/sched.h>
#include <linux/sched/cputime.h>
#include <linux/atomic.h>
#include <linux/list.h>
#include <linux/rcupdate.h>
#include <linux/jump_label.h>

#define SCHED_BORE_AUTHOR   "Masahito Suzuki"
#define SCHED_BORE_PROGNAME "BORE CPU Scheduler modification"

#define SCHED_BORE_VERSION  "7.0.0"

/*
 * android12-5.10 (CFS) backport. The burst-penalty engine, the reweighting it
 * drives and the fork-time inheritance are upstream's; upstream's EEVDF-only
 * parts (slice protection, deadline rescaling, sleep credit, futex placement,
 * base-slice tuning) have no CFS counterpart and are not carried. The state
 * lives in sched_entity's KABI-reserved slots (include/linux/sched.h), and
 * the sysctls are uint (5.10 has no proc_dou8vec_minmax).
 */
extern uint __read_mostly sched_bore;
DECLARE_STATIC_KEY_TRUE(sched_bore_key);
extern uint __read_mostly sched_burst_inherit_type;
extern uint __read_mostly sched_burst_smoothness;
extern uint __read_mostly sched_burst_penalty_offset;
extern uint __read_mostly sched_burst_penalty_scale;
extern uint __read_mostly sched_burst_cache_lifetime;

static inline u8 bore_score(struct task_struct *p)
{ return p->se.burst_penalty >> 8; }

extern u8   effective_prio_bore(struct task_struct *p);
extern void update_curr_bore(struct task_struct *p, u64 delta_exec);
extern void restart_burst_bore(struct task_struct *p);
extern void task_fork_bore(struct task_struct *p, struct task_struct *parent,
							u64 clone_flags, u64 now);
extern void sched_init_bore(void);
extern void reset_task_bore(struct task_struct *p);

extern int  sched_bore_update_handler(struct ctl_table *table,
	int write, void *buffer, size_t *lenp, loff_t *ppos);
extern int  sched_burst_inherit_type_update_handler(struct ctl_table *table,
	int write, void *buffer, size_t *lenp, loff_t *ppos);

#endif /* _KERNEL_SCHED_BORE_H */
