puts "=== INFO COMMANDS ==="
foreach c [lsort [info commands]] { puts $c }
puts "=== END ==="
puts "=== LSORT: package require ==="
catch {puts [package names]} e
puts $e
exit
