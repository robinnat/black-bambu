import Foundation

/// Example reports. Invented serial numbers and names.
enum Fixtures {
    static let serial = "0300AA000000000"

    static func data(_ json: String) -> Data { Data(json.utf8) }

    /// Full report of an A1 mini without an AMS, while printing.
    static let a1miniPrinting = data("""
    {"print":{"command":"push_status","msg":0,"sequence_id":"1",
     "gcode_state":"RUNNING","stg_cur":0,"mc_percent":42,"mc_remaining_time":72,
     "layer_num":120,"total_layer_num":286,
     "nozzle_temper":219.4,"nozzle_target_temper":220,"bed_temper":60.1,"bed_target_temper":60,
     "spd_lvl":2,"spd_mag":100,"cooling_fan_speed":"9","print_error":0,"hms":[],"wifi_signal":"-48dBm",
     "subtask_name":"Headphone stand","gcode_file":"Headphone stand.gcode.3mf","task_id":"0","gcode_file_prepare_percent":"100",
     "ams":{"ams":[],"ams_exist_bits":"0","tray_exist_bits":"0","tray_now":"255"},
     "vt_tray":{"id":"254","tray_type":"PLA","tray_color":"F2754EFF","remain":0}}}
    """)

    /// Full report of a machine at rest with an AMS.
    static let idleWithAMS = data("""
    {"print":{"command":"push_status","msg":0,
     "gcode_state":"IDLE","stg_cur":0,"mc_percent":0,"mc_remaining_time":0,"layer_num":0,"total_layer_num":0,
     "nozzle_temper":27.8,"nozzle_target_temper":0,"bed_temper":29.7,"bed_target_temper":0,"spd_lvl":2,"print_error":0,
     "subtask_name":"","gcode_file":"","task_id":"0",
     "ams":{"ams":[{"id":"0","tray":[
        {"id":"0","tray_type":"PLA","tray_color":"76D9F4FF"},
        {"id":"1","tray_type":"PETG","tray_color":"FFF144FF"},
        {"id":"2"},
        {"id":"3","tray_type":"PLA","tray_color":"FF80FF00"}]}],
      "ams_exist_bits":"1","tray_now":"1"},
     "vt_tray":{"id":"254","tray_type":"ABS","tray_color":"000000FF"}}}
    """)
}
