# openvfs-go

## Rakefile

```sh
rake --tasks
```

## Tmuxinator

Good for visual testing of the file transfer.

```sh
tmuxinator start -p .tmuxinator-dev.yml
tmuxinator start -p .tmuxinator-test.yml
```

## Testing

Run tests in stages

```
time timeout 300 ansible-playbook tests/standard-client-a-solo.yml --tags setup
time timeout 300 ansible-playbook tests/standard-client-a-solo.yml --tags step-1
time timeout 300 ansible-playbook tests/standard-client-a-solo.yml --tags step-2
time timeout 300 ansible-playbook tests/standard-client-a-solo.yml --tags step-3
```

Profile timings for stages

```
ANSIBLE_CALLBACKS_ENABLED=ansible.posix.profile_tasks time timeout 300 ansible-playbook tests/standard-client-a-solo.yml --tags step-3
```
