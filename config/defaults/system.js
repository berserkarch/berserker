.pragma library

var data = {
    "disks": ["/"],
    "language": "auto",
    "idle": {
        "general": {
            "lock_cmd": "berserker lock",
            "before_sleep_cmd": "loginctl lock-session",
            "after_sleep_cmd": "berserker screen on"
        },
        "listeners": [
            {
                "timeout": 150,
                "onTimeout": "berserker brightness 10 -s",
                "onResume": "berserker brightness -r"
            },
            {
                "timeout": 300,
                "onTimeout": "loginctl lock-session"
            },
            {
                "timeout": 330,
                "onTimeout": "berserker screen off",
                "onResume": "berserker screen on"
            },
            {
                "timeout": 1800,
                "onTimeout": "berserker suspend"
            }
        ]
    },
    "ocr": {
        "eng": true,
        "spa": true,
        "lat": false,
        "jpn": false,
        "chi_sim": false,
        "chi_tra": false,
        "kor": false
    },
    "pomodoro": {
        "workTime": 1500,
        "restTime": 300,
        "autoStart": false,
        "syncSpotify": false
    },
    "clipboard": {
        "tmpfs": false
    }
}
