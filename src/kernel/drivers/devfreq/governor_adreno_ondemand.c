// SPDX-License-Identifier: GPL-2.0-only
/*
 * Adreno GPU ondemand devfreq governor for the creek kernel tree.
 *
 * A GPU-flavoured simple ondemand: works from the devfreq_dev_status that kgsl
 * fills (total_time / busy_time in microseconds, current_frequency Hz) and adds
 * a quick ramp on high load and a damped drop, no touch/thermal hooks.
 * Selectable at runtime:
 *   echo adreno-ondemand > /sys/class/devfreq/kgsl-3d0/governor
 */
#include <linux/devfreq.h>
#include <linux/errno.h>
#include <linux/module.h>
#include <linux/math64.h>
#include "governor.h"

#define AO_UPTHRESHOLD		85
#define AO_DOWNDIFFERENTIAL	10

static int devfreq_adreno_ondemand_func(struct devfreq *df, unsigned long *freq)
{
	struct devfreq_dev_status *stat;
	unsigned long long a, b;

	if (devfreq_update_stats(df))
		return -EINVAL;
	stat = &df->last_status;

	if (stat->total_time == 0 || stat->current_frequency == 0) {
		*freq = DEVFREQ_MAX_FREQ;
		return 0;
	}
	if (stat->busy_time >= (1 << 24) || stat->total_time >= (1 << 24)) {
		stat->busy_time >>= 7;
		stat->total_time >>= 7;
	}
	if (stat->busy_time * 100 > stat->total_time * AO_UPTHRESHOLD) {
		*freq = DEVFREQ_MAX_FREQ;
		return 0;
	}
	if (stat->busy_time * 100 >
	    stat->total_time * (AO_UPTHRESHOLD - AO_DOWNDIFFERENTIAL)) {
		*freq = stat->current_frequency;
		return 0;
	}
	a = stat->busy_time * stat->current_frequency;
	b = div_u64(a, stat->total_time);
	b *= 100;
	b = div_u64(b, (AO_UPTHRESHOLD - AO_DOWNDIFFERENTIAL / 2));
	*freq = (unsigned long)b;
	return 0;
}

static int devfreq_adreno_ondemand_handler(struct devfreq *devfreq,
					   unsigned int event, void *data)
{
	switch (event) {
	case DEVFREQ_GOV_START:
		devfreq_monitor_start(devfreq);
		break;
	case DEVFREQ_GOV_STOP:
		devfreq_monitor_stop(devfreq);
		break;
	case DEVFREQ_GOV_UPDATE_INTERVAL:
		devfreq_update_interval(devfreq, (unsigned int *)data);
		break;
	case DEVFREQ_GOV_SUSPEND:
		devfreq_monitor_suspend(devfreq);
		break;
	case DEVFREQ_GOV_RESUME:
		devfreq_monitor_resume(devfreq);
		break;
	default:
		break;
	}
	return 0;
}

static struct devfreq_governor devfreq_adreno_ondemand = {
	.name = "adreno-ondemand",
	.attrs = DEVFREQ_GOV_ATTR_POLLING_INTERVAL | DEVFREQ_GOV_ATTR_TIMER,
	.get_target_freq = devfreq_adreno_ondemand_func,
	.event_handler = devfreq_adreno_ondemand_handler,
};

static int __init devfreq_adreno_ondemand_init(void)
{
	return devfreq_add_governor(&devfreq_adreno_ondemand);
}
subsys_initcall(devfreq_adreno_ondemand_init);

static void __exit devfreq_adreno_ondemand_exit(void)
{
	devfreq_remove_governor(&devfreq_adreno_ondemand);
}
module_exit(devfreq_adreno_ondemand_exit);
MODULE_LICENSE("GPL");
