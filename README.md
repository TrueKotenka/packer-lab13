# Практическая работа № 13. Сборка образа с Packer и запуск приложения через Ansible

Лев Шатохин, AMI

## Подготовка

Для запуска нужны Ubuntu 22.04 x86-64, доступ к интернету для загрузки пакетов и свободные порты 13222 и 13080. В WSL используется дистрибутив с именем `Ubuntu`. На новой установке выполните следующие команды в Ubuntu из корня репозитория.

```bash
sudo apt-get update
sudo apt-get install -y --no-install-recommends qemu-system-x86 qemu-utils genisoimage python3-venv curl openssh-client unzip
bash scripts/setup.sh
```

Скрипт устанавливает Packer, плагины и Ansible в `~/.local/share/packer-lab13`, загружает Debian 12 GenericCloud и сверяет контрольные суммы. Закрытые ключи создаются в каталоге запуска с правами только для владельца. В гостевую систему передаются открытые ключи. Перед завершением сборки удаляются ключи хоста и доступ временной ВМ.

## Запуск из PowerShell

В корне репозитория запустите полный цикл с восемью паузами для скриншотов.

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

## Ход работы и результаты

Для пошагового запуска выполняйте команды в одном терминале Ubuntu из корня репозитория. При наличии прав на `/dev/kvm` используется аппаратное ускорение. Без него доступна программная эмуляция TCG.

### 1. Проверка конфигурации Packer и Ansible

```bash
source scripts/env.sh
source scripts/new-run.sh
packer init .
packer validate .
for file in bake deploy reboot stop; do
  ansible-playbook -i ansible/inventory.ini --syntax-check "ansible/$file.yml"
done
```

![Версии Packer, Ansible и QEMU, проверка шаблона и четырёх плейбуков](evidence/screenshots/1.png)

### 2. Сборка образа с Packer и Ansible

[Шаблон HCL2](lab13.pkr.hcl) создаёт временную ВМ и запускает [первый плейбук](ansible/bake.yml).

```bash
packer build .
```

![Запуск временной ВМ, подключение по SSH и вызов Ansible из Packer](evidence/screenshots/2-1.png)

Роль `web_image` установила Python, Flask, Gunicorn и Nginx, скопировала [приложение](ansible/roles/web_image/files/app.py) и настроила прокси и службу systemd. До развёртывания обе службы оставались остановленными.

![Настройка приложения и Nginx, проверка конфигурации и итог 15 задач Ansible](evidence/screenshots/2-2.png)

### 3. Проверка готового образа

```bash
(
  cd "$LAB_RUN/image" &&
  qemu-img check lab13.qcow2 &&
  sha256sum lab13.qcow2 > SHA256SUMS &&
  sha256sum -c SHA256SUMS
)
```

Packer собрал образ за 56,244 с. Проверка диска прошла без ошибок, контрольная сумма SHA-256 совпала.

![Результат сборки, каталог образа, проверка QCOW2 и SHA-256](evidence/screenshots/3.png)

### 4. Создание ВМ и запуск приложения

[Второй плейбук](ansible/deploy.yml) создал диск на основе образа, запустил QEMU и дождался подключения по SSH и завершения cloud-init. Затем Ansible проверил маркер сборки и включил автозапуск Gunicorn и Nginx.

```bash
ansible-playbook -i ansible/inventory.ini ansible/deploy.yml
```

![Создание диска и ВМ, ожидание SSH и запуск служб](evidence/screenshots/4-1.png)

![Первый запуск ВМ с PID 3339, маркером packer-lab13 и ответами HTTP 200](evidence/screenshots/4-2.png)

### 5. Проверка исходного образа ВМ

```bash
qemu-img info -U "$LAB_RUN/vm/disk.qcow2"
ps -C qemu-system-x86_64 -o pid,etime,comm
```

Поле `backing file` указывает на образ `image/lab13.qcow2`, который собрал Packer. PID процесса QEMU — `3339`.

![Путь к базовому образу в выводе qemu-img и процесс QEMU](evidence/screenshots/5.png)

### 6. Проверка Flask через Nginx

```bash
curl -i http://127.0.0.1:13080/
curl -i http://127.0.0.1:13080/health
```

Оба запроса вернули HTTP 200 и заголовок `X-Lab-Proxy: nginx`. На главной странице отображаются имя и группа, а `/health` возвращает `{"status":"ok"}`.

![Ответы Nginx с HTML-страницей Flask и JSON от маршрута /health](evidence/screenshots/6.png)

### 7. Проверка автозапуска после перезагрузки

```bash
ansible-playbook -i ansible/inventory.ini ansible/reboot.yml
```

Идентификатор загрузки Debian изменился. Обе службы запустились автоматически и получили состояния `enabled` и `active`. Запросы на порт 80 внутри ВМ и к `/health` с хоста вернули HTTP 200.

![Идентификаторы загрузки до и после перезагрузки, состояние служб и ответы HTTP](evidence/screenshots/7.png)

### 8. Повторное развёртывание и остановка ВМ

```bash
ansible-playbook -i ansible/inventory.ini ansible/deploy.yml
curl -i http://127.0.0.1:13080/health
```

Ansible обнаружил работающую ВМ и пропустил создание диска и запуск нового процесса QEMU.

![Пропуск создания ресурсов при повторном запуске deploy.yml](evidence/screenshots/8-1.png)

PID остался равен `3339`. Для обоих узлов Ansible показал `changed=0` и `failed=0`. Приложение продолжило отвечать HTTP 200.

![Сравнение PID, сводка повторного запуска и ответ /health](evidence/screenshots/8-2.png)

```bash
ansible-playbook -i ansible/inventory.ini ansible/stop.yml
```

![Штатное выключение ВМ с сохранением диска и путь к образу](evidence/screenshots/8-3.png)

<details>
<summary>Журналы предыдущего контрольного запуска (PID 1798)</summary>

[Проверка инструментов](evidence/01-tools.txt) · [Сборка Packer и Ansible](evidence/02-build.txt) · [Образ](evidence/03-image.txt) · [Создание ВМ](evidence/04-deploy.txt) · [Диск ВМ](evidence/05-disk.txt) · [Ответы HTTP](evidence/06-http.txt) · [Перезагрузка](evidence/07-reboot.txt) · [Повторное развёртывание](evidence/08-repeat.txt)

</details>
