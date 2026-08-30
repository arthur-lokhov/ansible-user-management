# gemsoft.user_management — Роль Ansible для управления пользователями

Переиспользуемая [Ansible](https://www.ansible.com/)‑роль для централизованного управления пользователями Linux: создание и удаление учётных записей, принадлежность к группам, SSH‑доступ через публичные ключи (`authorized_keys`), sudo‑правила (`sudoers.d`) и опциональная настройка SSHD через drop‑in конфигурацию.

> **Происхождение проекта.** Эта роль была разработана в рабочем Git‑хранилище компании GemSoft.
> Она перенесена сюда в личное портфолио с разрешения наставника (ментора) и приведена к самостоятельному, публикуемому виду.
> Указания на внутреннюю инфраструктуру и рабочие данные намеренно удалены.

---

## Оглавление

- [Описание](#описание)
- [Требования](#требования)
- [Установка](#установка)
- [Пример использования](#пример-использования)
- [Параметры пользователей](#параметры-пользователей)
- [SSH-доступ](#ssh-доступ)
- [Sudo](#sudo)
- [Глобальные переменные](#глобальные-переменные)
- [Примеры](#примеры)
- [Алгоритм работы](#алгоритм-работы)
- [Запуск отдельных задач](#запуск-отдельных-задач)
- [Тестирование](#тестирование)
- [Замечания](#замечания)
- [Лицензия](#лицензия)

## Описание

Роль по списку `user_management_users`:

- **создаёт, изменяет и удаляет пользователей** — UID, первичная и дополнительные группы, home‑каталог, shell, GECOS, дата блокировки (`expiry`);
- **управляет SSH‑доступом** — публичные ключи в `authorized_keys`, права `0700`/`0600`, режим «только перечисленные ключи»;
- **выдаёт и отзывает sudo** — drop‑in файлы в `/etc/sudoers.d` c валидацией через `visudo -c`, произвольные команды и теги (NOPASSWD, SETENV, PASSWD);
- **настраивает SSHD** (опционально) — drop‑in `/etc/ssh/sshd_config.d/99-ansible-users.conf` с валидацией через `sshd -t`.

Поддерживаемые ОС:

- Debian (11+)
- Ubuntu (20.04+)
- Astra Linux

Всё управление декларативно: роль идемпотентна, её можно безопасно запускать многократно.

## Требования

| Name | Version |
|------|---------|
| [ansible-core](https://docs.ansible.com/ansible/latest/) | >= 2.10 |
| [community.general](https://docs.ansible.com/ansible/latest/collections/community/general/) | только для тестов (Molecule) |

## Установка

### Через requirements.yml

```yaml
roles:
  - name: gemsoft.user_management
    src: https://github.com/<owner>/<repo>.git
    scm: git
    version: main
```

Установка:

```bash
ansible-galaxy role install -r requirements.yml
```

### Через ansible-galaxy

```bash
ansible-galaxy role install git+https://github.com/<owner>/<repo>.git
```

## Пример использования

```yaml
- hosts: all
  become: true

  roles:
    - role: gemsoft.user_management
      user_management_users:
        - name: admin
          uid: 3001
          groups:
            - sudo
            - adm
          ssh_public_keys:
            - "{{ lookup('file', 'keys/admin_id_ed25519.pub') }}"
          sudo: true
```

После выполнения:

- будет создан пользователь `admin` с UID `3001`;
- будут обеспечены группы `sudo` и `adm`;
- публичный ключ появится в `~admin/.ssh/authorized_keys`;
- пользователь получит полные sudo‑права.

### Альтернатива: include_role

Подходит, если нужно запустить роль по условию или в середине плейбука:

```yaml
- hosts: all
  become: true

  tasks:
    - name: Configure users for production only
      ansible.builtin.include_role:
        name: gemsoft.user_management
      vars:
        user_management_users:
          - name: devuser
            ssh_public_keys:
              - "{{ lookup('file', 'keys/devuser.pub') }}"
            sudo_commands:
              - command: /usr/bin/systemctl
                nopasswd: true
      when: inventory_hostname in groups['production']
```

## Параметры пользователей

Элементы переменной `user_management_users` (список словарей) поддерживают:

| Поле          | Обязателен | По умолчанию      | Описание                                   |
|-------------- | ---------- | ----------------- | ------------------------------------------ |
| `name`        | да         | —                 | Имя пользователя                           |
| `state`       | нет        | `present`         | `present` или `absent`                     |
| `uid`         | нет        | —                 | UID пользователя                           |
| `group`       | нет        | имя пользователя  | Первичная группа (для `.ssh` и home)       |
| `groups`      | нет        | `[]`              | Дополнительные группы (автосоздание)       |
| `append`      | нет        | `true`            | Добавлять или заменять группы              |
| `home`        | нет        | `/home/<name>`    | Домашний каталог                           |
| `home_create` | нет        | `true`            | Создавать home‑каталог                     |
| `password`    | нет        | —                 | SHA‑512 хэш пароля (Ansible Vault)         |
| `shell`       | нет        | `/bin/bash`       | Оболочка пользователя                      |
| `system`      | нет        | `false`           | Системный пользователь                     |
| `comment`     | нет        | —                 | GECOS‑описание (без двоеточий)             |
| `expiry`      | нет        | —                 | Дата блокировки, `YYYY-MM-DD`              |
| `remove_home` | нет        | `false`           | Удалять home при `state: absent`           |

## SSH-доступ

> SSH‑доступ в этой роли управляется **только через публичные ключи** — парольная аутентификация здесь не предусмотрена.

| Поле                        | Обязателен | По умолчанию | Описание                                   |
| --------------------------- | ---------- | ------------ | ------------------------------------------ |
| `ssh_public_keys`           | нет        | `[]`         | Публичные ключи для `authorized_keys`      |
| `authorized_keys_exclusive` | нет        | `false`      | Удалять ключи, не указанные в списке       |
| `remove_ssh`                | нет        | `false`      | Удалять `.ssh` при удалении пользователя   |

Каталог `.ssh` создаётся с правами `0700`, файл `authorized_keys` — `0600`, владелец и группа берутся из пользователя (`group`).

## Sudo

| Поле            | Обязателен | По умолчанию | Описание                  |
| --------------- | ---------- | ------------ | ------------------------- |
| `sudo`          | нет        | `false`      | Полный sudo (`ALL`)       |
| `sudo_commands` | нет        | `[]`         | Произвольные sudo-правила |
| `sudo_remove`   | нет        | `false`      | Принудительно убрать sudo |

Правила из `sudo_commands`:

| Поле       | Обязателен | По умолчанию | Описание                                   |
| ---------- | ---------- | ------------ | ------------------------------------------ |
| `command`  | да         | —            | Команда или `ALL`                          |
| `runas`    | нет        | `ALL:ALL`    | Пользователь/группа, от имени которых      |
| `hosts`    | нет        | `ALL`        | Хосты (почти всегда `ALL`)                 |
| `nopasswd` | нет        | `false`      | `NOPASSWD:`                                |
| `tags`     | нет        | `""`         | Доп. теги: `SETENV`, `PASSWD`, `NOPASSWD` (двоеточие проставляется автоматически) |

Файлы создаются как `/etc/sudoers.d/<username>`, валидируются `visudo -c`. Удаляются только файлы с маркером роли — сторонние sudoers не затрагиваются.

## Глобальные переменные

| Переменная                                          | По умолчанию      | Описание                                  |
| --------------------------------------------------- | ----------------- | ----------------------------------------- |
| `user_management_default_authorized_keys_exclusive` | `false`           | Глобальный режим `exclusive` по умолчанию |
| `user_management_sshd_config`                       | `false`           | Включить drop‑in конфигурацию SSHD        |
| `user_management_sshd`                              | см. defaults      | Параметры SSHD (ключ → значение)          |
| `user_management_sudoers_dir`                       | `/etc/sudoers.d`  | Каталог sudoers‑файлов                    |
| `user_management_authorized_keys_template`          | `authorized_keys.j2` | Шаблон `authorized_keys`               |

## Примеры

Все примеры ниже — содержимое переменной:

```yaml
user_management_users:
```

### Только sudo без SSH

```yaml
- name: superpower
  uid: 3080

  sudo_commands:
    - command: ALL
      nopasswd: true
```

### Только SSH-доступ

```yaml
- name: developer

  ssh_public_keys:
    - "{{ lookup('file', 'keys/developer_id_ed25519.pub') }}"
```

Несколько ключей:

```yaml
- name: developer

  ssh_public_keys:
    - "{{ lookup('file', 'keys/developer1.pub') }}"
    - "{{ lookup('file', 'keys/developer2.pub') }}"
```

### Полный административный доступ

```yaml
- name: admin

  groups:
    - sudo

  ssh_public_keys:
    - "{{ lookup('file', 'keys/admin_id_ed25519.pub') }}"
  sudo: true
```

### Несколько sudo-команд

```yaml
- name: devops

  groups:
    - docker

  sudo_commands:
    - command: /usr/bin/systemctl
      nopasswd: true

    - command: /usr/bin/journalctl
      nopasswd: true

    - command: /usr/bin/apt update
      nopasswd: false

    - command: /usr/bin/passwd
      tags: "PASSWD:"
```

### SETENV и PASSWD

```yaml
- name: tagadmin

  sudo_commands:
    - command: ALL
      nopasswd: true

    - command: /usr/bin/ansible-playbook
      nopasswd: true
      tags: "SETENV"

    - command: /usr/bin/passwd
      tags: "PASSWD:"

    - command: /usr/sbin/reboot
      tags: "NOPASSWD: SETENV:"
```

Сгенерирует:

```text
tagadmin ALL=(ALL:ALL) NOPASSWD: ALL
tagadmin ALL=(ALL:ALL) SETENV: NOPASSWD: /usr/bin/ansible-playbook
tagadmin ALL=(ALL:ALL) PASSWD: /usr/bin/passwd
tagadmin ALL=(ALL:ALL) NOPASSWD: SETENV: /usr/sbin/reboot
```

> В sudoers применяется **последнее** совпавшее правило.

### Пароль через Vault

```bash
openssl passwd -6
# Ввести пароль (будет запрошен интерактивно)
# Результат: $6$rounds=656000$...
```

```bash
ansible-vault encrypt_string \
  --vault-password-file .vault_pass \
  '$6$rounds=656000$...'
```

```yaml
- name: vaultpass

  password: !vault |
    $ANSIBLE_VAULT;1.1;AES256
    663235643865303563383564353530333865...
```

### Сервисный пользователь

```yaml
- name: myapp

  uid: 3040
  system: true

  home: /nonexistent
  home_create: false

  shell: /usr/sbin/nologin
```

### Временный доступ с истечением срока

```yaml
- name: contractor

  uid: 3050

  expiry: "2027-12-31"

  sudo_commands:
    - command: /usr/bin/cat /var/log/app/*.log
```

### Эксклюзивные публичные ключи

```yaml
- name: fulltest

  ssh_public_keys:
    - "{{ lookup('file', 'keys/fulltest_id_ed25519.pub') }}"

  authorized_keys_exclusive: true
  sudo: true
```

### Удаление пользователя

```yaml
- name: olduser

  state: absent

  remove_home: true
  remove_ssh: true
```

### Отзыв sudo

```yaml
- name: developer

  sudo_remove: true
```

### SSHD drop-in конфигурация

```yaml
user_management_sshd_config: true

user_management_sshd:
  PasswordAuthentication: "no"
  PubkeyAuthentication: "yes"
```

## Алгоритм работы

### Пользователи (`tasks/users.yml`)

1. Валидация входных параметров (GECOS, `expiry`, формат пароля);
2. обеспечение дополнительных групп;
3. создание или обновление пользователя (UID, группы, home, shell, пароль, `expiry`);
4. удаление пользователя, если `state: absent` (`remove_home` опционально).

### SSH (`tasks/ssh.yml`)

1. Валидация, что `ssh_public_keys` — список;
2. создание каталога `.ssh`;
3. установка публичных ключей в `authorized_keys` через шаблон;
4. удаление `.ssh` при удалении пользователя (`remove_ssh`);
5. настройка SSHD через drop‑in (опционально).

### Sudo (`tasks/sudo.yml`)

1. Создание sudoers‑файлов в `/etc/sudoers.d` с валидацией `visudo -c`;
2. поиск файлов, подлежащих удалению (пользователь удалён, sudo отозван, либо правил больше нет);
3. перед удалением — проверка маркера роли в содержимом файла; сторонние sudoers не затрагиваются.

## Запуск отдельных задач

```bash
ansible-playbook playbook.yml -t users
ansible-playbook playbook.yml -t ssh
ansible-playbook playbook.yml -t sudo
```

Проверка синтаксиса:

```bash
ansible-playbook playbook.yml --syntax-check
```

## Тестирование

Быстрый запуск (создаёт venv и ставит Molecule + VirtualBox‑driver):

```bash
make setup
make test
```

Через прокси:

```bash
make setup PIP_EXTRA_ARGS="--proxy http://proxy:3128"
make test
```

Отдельные этапы:

```bash
make converge
make verify
make destroy
```

Проверяется на реальных ОС:

- Debian 12
- Ubuntu 24.04

Инструменты: Molecule, Vagrant, VirtualBox. Сценарий включает: синтаксис, создание, сходимость, идемпотентность, верификацию и очистку. Верификация проверяет пользователей и группы, UID и home, `authorized_keys` (включая реальный SSH‑коннект по ключу), sudoers и маркер роли, drop‑in SSHD, а также удаление пользователя и отзыв sudo.

## Замечания

- Пароль задаётся **только хэшем SHA‑512/yescrypt через Ansible Vault**. Plain‑text пароли отклоняются валидацией (`$5$`, `$6$`, `$y$`). Подготовка хэша — отдельный шаг вне роли.
- `sudo: true` — это именно «полные права» (`ALL`). Для точечного контроля используйте `sudo_commands` (при необходимости вместе с `command: ALL`).
- Роль удаляет sudoers‑файлы только с собственным маркером, поэтому безопасно сосуществует с другими инструментами управления системой.
- `authorized_keys_exclusive: true` заменяет содержимое файла: убедитесь, что указаны **все** нужные ключи.
- Каталог sudoers и шаблон `authorized_keys` перенастраиваются глобальными переменными, если политика компании отличается от дефолтной.
- Чтобы полагаться на стабильные версии в `requirements.yml`, репозиторий рекомендуется публиковать по тегам, например `v1.0.0`.

## Лицензия

Проект предназначен для портфолио. Подробнее об архитектуре и мотивации решений — в [ADR 0001](docs/adr/0001-user-management-role-design.md).