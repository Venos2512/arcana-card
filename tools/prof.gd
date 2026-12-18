extends SceneTree
var t:=0.0; var f:=0; var n:=0; var cpu:=0.0; var gpu:=0.0; var proc:=0.0; var worst:=0.0; var up:=false; var over:=0; var over_total:=0; var frames_total:=0
func _initialize():
	change_scene_to_file("res://view/main.tscn")
func _process(d):
	var rid=root.get_viewport_rid()
	if not up:
		RenderingServer.viewport_set_measure_render_time(rid,true); up=true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED); Engine.max_fps=0
	t+=d; f+=1; worst=max(worst,d); frames_total+=1
	if d>0.033:
		over+=1; over_total+=1; print("SLOW frame %.0f ms (frame #%d)" % [d*1000.0, frames_total])
	cpu+=RenderingServer.viewport_get_measured_render_time_cpu(rid); gpu+=RenderingServer.viewport_get_measured_render_time_gpu(rid)
	proc+=Performance.get_monitor(Performance.TIME_PROCESS)*1000.0
	if t>=5.0:
		n+=1
		print("S%02d fps=%.0f worst=%.0fms gpu=%.2f rcpu=%.2f proc=%.2f draws=%d prims=%d objs=%d vram=%.0fMB nodes=%d lights=%d vp=%d over33=%d total_over33=%d/%d" % [n,f/t,worst*1000,gpu/f,cpu/f,proc/f,Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1e6,Performance.get_monitor(Performance.OBJECT_NODE_COUNT),root.find_children("*","Light3D",true,false).size(),root.find_children("*","SubViewport",true,false).size(),over,over_total,frames_total])
		over=0
		t=0;f=0;cpu=0;gpu=0;proc=0;worst=0
	return false
