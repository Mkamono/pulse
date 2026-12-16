#include <stdlib.h>
#include <limits.h>
#include <sys/param.h>
#include <libproc.h>
#include <sys/sysctl.h>
#include <net/if.h>
#include <net/route.h>
#include <mach/mach.h>
#include <sys/statvfs.h>
#include <string.h>

static inline void traffic(void (^record)(unsigned int, uint64_t, uint64_t)) {
    int mib[] = {CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0};
    size_t n = 0;
    if (sysctl(mib,6,NULL,&n,NULL,0)) return;
    char *buf = malloc(n);
    if (!buf) return;
    if (!sysctl(mib,6,buf,&n,NULL,0)) {
        for (size_t i=0; i+sizeof(struct if_msghdr2)<=n;) {
            struct if_msghdr2 *m = (void *)(buf+i);
            if (!m->ifm_msglen) break;
            i += m->ifm_msglen;
            if (m->ifm_type != RTM_IFINFO2 || !(m->ifm_flags & IFF_UP)) continue;
            char name[IFNAMSIZ];
            if (!if_indextoname(m->ifm_index,name) || strncmp(name,"en",2)) continue;
            record(m->ifm_index, m->ifm_data.ifi_ibytes, m->ifm_data.ifi_obytes);
        }
    }
    free(buf);
    return;
}

typedef struct {
    uint64_t app, wired, compressed, swap;
    int pressure;
} Memory;

static inline Memory memoryStats(void) {
    Memory m = {0};
    vm_statistics64_data_t v;
    mach_msg_type_number_t n = HOST_VM_INFO64_COUNT;
    mach_port_t host = mach_host_self();
    if (!host_statistics64(host,HOST_VM_INFO64,(host_info64_t)&v,&n)) {
        m.app = (v.internal_page_count - MIN(v.internal_page_count,v.purgeable_count))*vm_kernel_page_size;
        m.wired = v.wire_count * vm_kernel_page_size;
        m.compressed = v.compressor_page_count * vm_kernel_page_size;
    }
    mach_port_deallocate(mach_task_self(),host);
    struct xsw_usage swap;
    size_t size = sizeof(swap);
    if (!sysctlbyname("vm.swapusage",&swap,&size,NULL,0)) m.swap = swap.xsu_used;
    size = sizeof(m.pressure);
    sysctlbyname("kern.memorystatus_vm_pressure_level",&m.pressure,&size,NULL,0);
    return m;
}

static inline void processes(void (^record)(pid_t, const char *, uint64_t, uint64_t)) {
    // The process list can grow between the size query and the read.
    int capacity = proc_listallpids(NULL, 0);
    if (capacity <= 0) return;
    pid_t *ids;
    int count;
    for (;;) {
        if (capacity > INT_MAX / sizeof(pid_t) / 2) return;
        capacity *= 2;
        ids = malloc(capacity * sizeof(pid_t));
        if (!ids) return;
        count = proc_listallpids(ids, (int)(capacity * sizeof(pid_t)));
        if (count < capacity) break;
        free(ids);
    }
    for (int i = 0; i < count; i++) {
        struct proc_taskinfo info;
        if (proc_pidinfo(ids[i], PROC_PIDTASKINFO, 0, &info, sizeof(info)) != sizeof(info)) continue;
        char name[2 * MAXCOMLEN + 1];
        if (proc_name(ids[i], name, sizeof(name)) <= 0) continue;
        record(ids[i], name, info.pti_total_user + info.pti_total_system, info.pti_resident_size);
    }
    free(ids);
}
