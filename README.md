# STM32 FTP Server

A very basic FTP server written in Ada that runs on an STM32F746G Discovery board. This server does not encompass all features of FTP (particularly not modern ones since RFC 959). This application serves and stores files on its microSD card over Ethernet and displays connection status on the integrated LCD.

![The board's LCD during a download](docs/images/download.png)

Built as the final project for ENPM818M at the University of Maryland.

## Features

- Standard FTP (RFC 959) with passive-mode data connections (`PASV`, `EPSV`)
- Uploading, downloading, listing and managing files: `STOR`, `RETR`, `LIST`, `NLST`, `DELE`, `MKD`, `RMD`, `CWD`, `CDUP`, `PWD`
- File modification times through `MDTM` with the clock set from NTP
- IP address via DHCP (utilizing the ada-enet package)
- Basic TCP support extension

## Hardware

- STM32F746G-DISCO board
- A microSD card formatted FAT32

## Building

The project uses [Alire](https://alire.ada.dev/) and the `gnat_arm_elf` 12.2.1 cross compiler.

```sh
alr build
```

The firmware is written to `bin/ftp_server`.

## Flashing

With [OpenOCD](https://openocd.org/) installed and the board connected over USB:

```sh
openocd -f board/stm32f746g-disco.cfg -c "program bin/ftp_server verify reset exit"
```

In VS Code, the **Build** and **Flash** tasks in `.vscode/tasks.json` can be used instead.

## Using it

1. Insert the microSD card, plug in Ethernet cable, and power the board.
2. Wait for the LCD to show the board's IP address.
3. Connect with any FTP client (FileZilla, WinSCP, or the command line) on port 21 in passive mode.

| User | Password |
|---|---|
| `admin` | `stm32` |
| `student` | `enpm818m` |

The credentials are set in `Login_OK` in `src/ftp/ftp.adb`.

## Screenshots

The LCD shows the board's network status, the connected client, and the progress of the current transfer.

| Client connected | Uploading | Downloading |
|---|---|---|
| ![A client logged in](docs/images/connected.png) | ![An upload in progress, with bytes received so far](docs/images/upload.png) | ![A download in progress, with the percentage done](docs/images/download.png) |

An upload's size isn't known until it ends, so the server shows the bytes received so far under a moving activity bar. A download shows the percentage done.

## Limitations

- One client at a time.
- Passive mode only: `PORT` and `EPRT` are refused.
- All transfers are binary (`TYPE I`).
- IPv4 only.
- File names should be plain ASCII; accented letters are not converted to or from UTF-8.
- No support for renaming files.