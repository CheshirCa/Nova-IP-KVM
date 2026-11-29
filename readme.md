# Nova IP KVM v2

![Nova IP KVM: видео и меню OSD / video with OSD](Doc/Screen5.jpg)

**RU:** Экспериментальный клиент и сервер для удалённого управления VGA/PS/2 KVM через видеозахват и PiKVM HID Bridge. Сервер Windows передаёт MJPEG и команды ввода; клиент работает на компьютере оператора.

**EN:** An experimental client and server for remote access to a VGA/PS/2 KVM using video capture and a PiKVM HID Bridge. The Windows server streams MJPEG and relays input; the client runs on the operator's computer.

**RU — оборудование проекта:** 16-портовый KVM Nova KNV116D; конвертер Vention VGA→HDMI; донгл захвата Rullz HDMI→USB; Raspberry Pi Pico (RP2040) с PiKVM HID Bridge и четырёхканальным преобразователем уровней BSS138; кабели VGA, HDMI, USB и PS/2. Для некоторых машин использовался переходник 2×PS/2→USB.

**EN — project hardware:** Nova KNV116D 16-port KVM; Vention VGA-to-HDMI converter; Rullz HDMI-to-USB capture dongle; Raspberry Pi Pico (RP2040) with PiKVM HID Bridge and a four-channel BSS138 level shifter; VGA, HDMI, USB and PS/2 cables. A 2×PS/2-to-USB adapter was used for some machines.

- [Документация на русском](Doc/README.ru.md)
- [English documentation](Doc/README.en.md)
- [License / Лицензия](LICENSE) — non-commercial use only.
- Author / Автор: [CheshirCa](https://t.me/cheshircanest)

**RU:** Трафик не шифруется; используйте только доверенную сеть. Проект экспериментальный.

**EN:** Traffic is not encrypted; use only on a trusted network. This project is experimental.
