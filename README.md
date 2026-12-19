# Практическая работа № 13. Сборка образа с Packer и запуск приложения через Ansible

Лев Шатохин, AMI

Одна виртуальная машина Debian 12 на QEMU/KVM. Сборка и запуск выполняются в Ubuntu 22.04 под WSL 2. Packer 1.11.2 использует плагины QEMU и Ansible 1.1.4. Версия ansible-core — 2.17.14.

```text
Windows или WSL, 127.0.0.1:13080
  → Debian, Nginx :80
  → Gunicorn 127.0.0.1:8000
  → Flask, маршруты / и /health
```

## Образ

Контрольная сборка в WSL

```text
/home/kotenka/.local/share/packer-lab13/runs/20261219-133632-bcLB/image/lab13.qcow2
```

Путь к последней сборке можно вывести из Ubuntu.

```bash
source scripts/env.sh
echo "$LAB_RUN/image/lab13.qcow2"
```

Параметр `image_path` задаётся в [group_vars/all.yml](ansible/group_vars/all.yml). При каждом новом запуске Packer создаёт отдельный каталог. Диск ВМ `vm/disk.qcow2` хранит изменения относительно образа. Пока нужен этот диск, базовый файл должен оставаться на месте.

## Подготовка

Для запуска нужны Ubuntu 22.04 x86-64, доступ к интернету для загрузки пакетов и свободные порты 13222 и 13080. В WSL используется дистрибутив с именем `Ubuntu`. На новой установке выполните следующие команды в Ubuntu из корня репозитория.

```bash
sudo apt-get update
sudo apt-get install -y --no-install-recommends qemu-system-x86 qemu-utils genisoimage python3-venv curl openssh-client unzip
bash scripts/setup.sh
```

Скрипт устанавливает Packer, плагины и Ansible в `~/.local/share/packer-lab13`, загружает Debian 12 GenericCloud и сверяет контрольные суммы. Закрытые ключи создаются в каталоге запуска с правами только для владельца. В гостевую систему передаются открытые ключи. Перед завершением сборки удаляются ключи хоста и доступ временной ВМ.

## Запуск из PowerShell

Откройте терминал в корне репозитория. Для полного цикла с паузами для восьми скриншотов выполните команду

```powershell
.\lab13.cmd shots
```

Для полного цикла без пауз используйте `.\lab13.cmd run`. В обоих случаях после проверок ВМ штатно выключается, образ и рабочий диск сохраняются. Если в Ubuntu доступно устройство KVM, оболочка запускает сценарий от обычного пользователя с группой `kvm` только на время процесса.

| Команда | Действие |
| --- | --- |
| `.\lab13.cmd tools` | Проверить зависимости и версии |
| `.\lab13.cmd resume` | Продолжить с последней сборки, начиная с экрана 02 |
| `.\lab13.cmd start` | Запустить ВМ из последней сборки и проверить HTTP |
| `.\lab13.cmd check` | Проверить запуск, перезагрузку и повторное развёртывание |
| `.\lab13.cmd stop` | Штатно выключить ВМ с сохранением её диска |

## Отдельные команды в Ubuntu

Все команды выполняются в одном терминале из корня репозитория. При наличии прав на `/dev/kvm` используется аппаратное ускорение. Без него доступна программная эмуляция TCG.

### 1. Сборка

[Шаблон HCL2](lab13.pkr.hcl) создаёт временную ВМ. [Первый Playbook](ansible/bake.yml) через роль `web_image` устанавливает Python, Flask, Gunicorn и Nginx, копирует [приложение](ansible/roles/web_image/files/app.py), конфигурацию прокси и unit systemd. Обе службы остаются остановленными до развёртывания.

```bash
source scripts/env.sh
source scripts/new-run.sh
packer init .
packer validate .
packer build .
(cd "$LAB_RUN/image" && qemu-img check lab13.qcow2 && sha256sum lab13.qcow2 > SHA256SUMS)
```

### 2. Создание и запуск ВМ

[Второй Playbook](ansible/deploy.yml) создаёт диск на основе образа, запускает QEMU, ожидает SSH и cloud-init, проверяет маркер сборки и включает обе службы. При повторе он проверяет PID и путь к диску работающей ВМ.

```bash
ansible-playbook -i ansible/inventory.ini ansible/deploy.yml
qemu-img info -U "$LAB_RUN/vm/disk.qcow2"
curl -i http://127.0.0.1:13080/
curl -i http://127.0.0.1:13080/health
```

### 3. Проверка перезагрузки и повторного запуска

```bash
ansible-playbook -i ansible/inventory.ini ansible/reboot.yml
ansible-playbook -i ansible/inventory.ini ansible/deploy.yml
curl -i http://127.0.0.1:13080/health
ansible-playbook -i ansible/inventory.ini ansible/stop.yml
```

## Результаты

В контрольном запуске Packer собрал образ за 53,5 с. После перезагрузки идентификатор загрузки Debian изменился. Обе службы имели состояния `enabled` и `active`. Главная страница на порту 80 ВМ и маршрут `/health` с хоста вернули HTTP 200. При повторном развёртывании PID QEMU остался равен 1798. В сводке Ansible у обоих узлов `changed=0` и `failed=0`.

[Проверка инструментов](evidence/01-tools.txt) · [Сборка Packer и Ansible](evidence/02-build.txt) · [Образ](evidence/03-image.txt) · [Создание ВМ](evidence/04-deploy.txt) · [Диск ВМ](evidence/05-disk.txt) · [Ответы HTTP](evidence/06-http.txt) · [Перезагрузка](evidence/07-reboot.txt) · [Повторное развёртывание](evidence/08-repeat.txt)
