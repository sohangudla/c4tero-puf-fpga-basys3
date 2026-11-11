open_project mb_soc_proj/mb_soc_proj.xpr
generate_target simulation [get_files */c4tero_mb_soc.bd]
export_ip_user_files -of_objects [get_files */c4tero_mb_soc.bd] -no_script -sync -force -quiet
puts "=========================================================="
puts " GENERATED SIMULATION TARGETS FOR MICROBLAZE SOC!"
puts "=========================================================="
exit
