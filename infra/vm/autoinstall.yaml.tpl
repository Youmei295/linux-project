#cloud-config
# Rendered by New-LabVM.ps1 outside Git, then expanded by VBoxManage.
autoinstall:
  version: 1
  refresh-installer:
    update: false
  locale: en_US.UTF-8
  keyboard:
    layout: us
  source:
    id: ubuntu-server-minimal
  identity:
    hostname: '@@VBOX_INSERT_HOSTNAME_WITHOUT_DOMAIN@@'
    username: '@@VBOX_INSERT_USER_LOGIN@@'
    realname: '@@VBOX_INSERT_USER_FULL_NAME@@'
    password: '@@VBOX_INSERT_USER_PASSWORD_SHACRYPT512@@'
  ssh:
    install-server: true
    allow-pw: false
    authorized-keys:
      - '__SSH_PUBLIC_KEY__'
  network:
    version: 2
    ethernets:
      enp0s3:
        dhcp4: true
        dhcp6: false
      enp0s8:
        dhcp4: false
        dhcp6: false
        accept-ra: false
        addresses: [__LAB_IP__/24]
        optional: true
  storage:
    layout:
      name: direct
    swap:
      size: 1073741824
  user-data:
    timezone: Asia/Ho_Chi_Minh
    preserve_hostname: true
  late-commands:
    - curtin in-target --target=/target -- /bin/sh -c "printf 'Port 2222\nPermitRootLogin no\nPasswordAuthentication no\n' > /etc/ssh/sshd_config.d/00-notes-lab.conf"
    - curtin in-target --target=/target -- systemctl enable ssh
    - curtin in-target --target=/target -- /bin/sh -c "printf '\n192.168.56.10 lab-svc app.lab status.lab\n192.168.56.11 lab-bak\n' >> /etc/hosts"
  shutdown: poweroff
