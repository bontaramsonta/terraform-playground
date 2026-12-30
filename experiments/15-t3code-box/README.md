# T3 Code box

Ubuntu 24.04 arm64 EC2 in ap-south-1 running T3 Code as a background service,
reached over Tailscale HTTPS, with
[T3 Connect](https://github.com/pingdotgg/t3code/blob/main/docs/user/remote-access.md)
kept on for mobile push notifications.

Terraform creates the AWS resources. Ansible does everything on the machine.
Destroy the box when it is not in use and rebuild it from here.

- Own VPC, public subnet. Inbound: only UDP 41641 for direct Tailscale
  connections. Without it traffic goes through a DERP relay.
- SSH works over Tailscale, or over SSM before Tailscale is up. Key pair from
  `~/.ssh/id_ed25519.pub`.
- The instance ignores `ami` changes, so a new Ubuntu image never replaces a
  configured box.

## Build

Once per Mac:

```sh
brew install ansible
brew install --cask session-manager-plugin
cp ansible/vars.example.yml ansible/vars.local.yml   # then fill it in
```

`vars.local.yml` holds the tailnet name, git identity, repo list and `.env`
paths. It is git-ignored and MUST stay that way: this repo is public.

```sh
terraform init && terraform apply
ID=$(terraform output -raw instance_id)
cd ansible
ansible-playbook site.yml -e instance_id=$ID         # over SSM
```

Then sign in on the box. An old `t3code-box` machine MUST be removed from the
Tailscale admin first, or the new one gets a different name.

```sh
aws ssm start-session --region ap-south-1 --target $ID   # then: sudo -iu ubuntu
sudo tailscale up --hostname=t3code-box --operator=ubuntu
gh auth login -h github.com -p https -w
claude                                    # sign in to the provider
resend login
aws sso login --use-device-code
t3 up --connect                           # T3 Connect sign-in
t3 connect publish                        # mobile push notifications
t3 pair --tailscale --ttl 30m             # https://t3code-box.<tailnet>.ts.net/
```

Run the playbook again, now over Tailscale. It clones the repos, copies the
`.env` files and sets up `tailscale serve`. A rebuilt box has a new SSH host
key, so forget the old one first:

```sh
ssh-keygen -R t3code-box
ansible-playbook site.yml
```

Add the pairing link in the app with **Add route**, then move the Tailscale
route to the top. For Claude remote control, run this in
`~/claude-workspace`:

```sh
claude remote-control --name t3code-box
```

## Update

The playbook is safe to run again. Preview first:

```sh
ansible-playbook site.yml --check --diff
ansible-playbook site.yml --tags config   # skills, CLAUDE.md, git, AWS config
```

Tags: `system`, `tools`, `config`, `workspace`. Skills come from this Mac's
`~/.claude/skills`; skills that exist only on the box are kept. Installed
tools, cloned repos and existing `.env` files are left as they are.

## Teardown

The root volume is not kept. Before destroying, push or copy off anything
that exists only on the box: uncommitted changes, stashes, `.env` edits, T3
and Claude history, browser logins.

1. Run `t3 connect logout` on the box, or **Deregister** in the T3 Connect
   page.
2. Remove the machine from the Tailscale admin.
3. `terraform destroy`
4. Release any Elastic IP attached by hand. Terraform does not know about it.
