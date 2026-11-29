# PiKVM HID–PS/2 Bridge firmware

## English

Nova IP KVM uses the original PiKVM Pico HID–PS/2 Bridge firmware on a first-generation Raspberry Pi Pico (RP2040). The firmware is a separate third-party project and is **not included** in this repository.

- [PiKVM Pico HID–PS/2 Bridge documentation and wiring](https://docs.pikvm.org/pico_hid_bridge/)
- [PiKVM firmware source](https://github.com/pikvm/kvmd/tree/master/hid/pico)
- [Current firmware download](https://github.com/pikvm/kvmd/raw/refs/heads/master/firmware/org.pikvm.hid.v1.rp2040/firmware.uf2)
- [Firmware file at the commit used as a development reference](https://github.com/pikvm/kvmd/blob/6881ef017bd143eeb36338734d95d5509ef5ac80/firmware/org.pikvm.hid.v1.rp2040/firmware.uf2)

The UF2 supplied by the operator during development had SHA-256 `0B88803297B5AAAF626DC99F1A07F3ED8D7AECAC2110F2EBE8F93BD71407151F`, matching the file at that commit. The Pico flash was not independently read back, so this does not independently verify the installed firmware. Follow PiKVM's current instructions and third-party license terms when obtaining and installing firmware.

## Русский

Nova IP KVM использует оригинальную прошивку PiKVM Pico HID–PS/2 Bridge на Raspberry Pi Pico первого поколения (RP2040). Прошивка является отдельным сторонним проектом и **не входит** в этот репозиторий.

- [Документация и схема подключения PiKVM Pico HID–PS/2 Bridge](https://docs.pikvm.org/pico_hid_bridge/)
- [Исходники прошивки PiKVM](https://github.com/pikvm/kvmd/tree/master/hid/pico)
- [Загрузка актуальной прошивки](https://github.com/pikvm/kvmd/raw/refs/heads/master/firmware/org.pikvm.hid.v1.rp2040/firmware.uf2)
- [Файл прошивки в коммите, использованном как ориентир при разработке](https://github.com/pikvm/kvmd/blob/6881ef017bd143eeb36338734d95d5509ef5ac80/firmware/org.pikvm.hid.v1.rp2040/firmware.uf2)

Предоставленный оператором во время разработки UF2 имел SHA-256 `0B88803297B5AAAF626DC99F1A07F3ED8D7AECAC2110F2EBE8F93BD71407151F`, совпавший с файлом этого коммита. Flash Pico отдельно не считывался, поэтому это не является независимой проверкой установленной прошивки. При получении и установке прошивки следуйте актуальной инструкции и лицензионным условиям PiKVM.
