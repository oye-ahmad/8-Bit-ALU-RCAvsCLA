#!/usr/bin/env python3
"""Print the CEP table metrics for run directories, typical corner unless noted."""
import csv,sys,re,os,json
def f(run):
    m=dict(csv.reader(open(run+'/final/metrics.csv')))
    g=lambda k:float(m.get(k,'nan'))
    tt=run+'/55-openroad-stapostpnr/nom_tt_025C_1v80/'
    if not os.path.isdir(tt):
        import glob; tt=glob.glob(run+'/*-openroad-stapostpnr/nom_tt_025C_1v80/')[0]
    import glob
    st=open(glob.glob(run+'/*-yosys-synthesis/reports/stat.rpt')[0]).read()
    r={}
    r['synth_cells']=int(re.findall(r'^\s*(\d+)\s+\S+ cells',st,re.M)[-1])
    r['synth_area']=float(re.findall(r'Chip area for module .*: ([\d.]+)',st)[-1])
    r['cells_nofill_notap']=int(g('design__instance__count')-g('design__instance__count__class:fill_cell')-g('design__instance__count__class:tap_cell'))
    r['std_area_incl_tap']=g('design__instance__area__stdcell'); r['tap_area']=g('design__instance__area__class:tap_cell')
    r['core_area']=g('design__core__area'); r['util']=g('design__instance__utilization')
    p=[float(x) for x in re.search(r'^Total\s+(\S+)\s+(\S+)\s+(\S+)\s+(\S+)',open(tt+'power.rpt').read(),re.M).groups()]
    r['dyn_uW'],r['leak_uW'],r['tot_uW']=(p[0]+p[1])*1e6,p[2]*1e6,p[3]*1e6
    c='__corner:nom_tt_025C_1v80'
    r['setup_tt'],r['setup_worst']=g('timing__setup__ws'+c),g('timing__setup__ws')
    r['hold_tt'],r['hold_worst']=g('timing__hold__ws'+c),g('timing__hold__ws')
    r['tns']=(g('timing__setup__tns'),g('timing__hold__tns')); r['vio']=(g('timing__setup_vio__count'),g('timing__hold_vio__count'))
    r['slew_cap_fanout']=tuple(g('design__max_%s_violation__count'%x) for x in('slew','cap','fanout'))
    r['skew_tt_less_unc']=g('clock__skew__worst_setup'+c)-0.2
    r['buffers']={k:int(g('design__instance__count__class:'+k)) for k in('buffer','timing_repair_buffer','clock_buffer')}
    r['hold_bufs']=g('design__instance__count__hold_buffer'); r['setup_bufs']=g('design__instance__count__setup_buffer')
    r['wirelength']=g('route__wirelength'); r['vias']=g('route__vias')
    log=open(glob.glob(run+'/*-openroad-globalrouting/*globalrouting.log')[0]).read()
    r['congestion']=re.findall(r'^(met\d|Total)\s+\d+\s+\d+\s+([\d.]+%)\s+(.*)$',log,re.M)
    r['drc_route/magic/klayout']=(g('route__drc_errors'),g('magic__drc_error__count'),g('klayout__drc_error__count'))
    r['lvs/xor/antenna/pdn']=(g('design__lvs_error__count'),g('design__xor_difference__count'),g('route__antenna_violation__count'),g('design__power_grid_violation__count'))
    r['ir_drop_worst_mV']=g('ir__drop__worst')*1e3
    return r
for run in sys.argv[1:]:
    print('==',run)
    for k,v in f(run).items(): print('  %-24s %s'%(k,v))
