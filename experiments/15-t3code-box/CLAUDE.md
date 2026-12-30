# T3 Code box: working notes

Follow the **Build** section of `README.md` in order. It has three parts:

1. Claude runs `terraform apply` once the user approves it, then the playbook
   over SSM.
2. **The user does the sign-ins.** Stop after the first playbook run, give the
   user the sign-in commands from `README.md`, and wait. Do not run them, and
   do not ask for passwords, tokens or codes in chat. Remind the user to remove
   any old `t3code-box` machine from the Tailscale admin first.
3. When the user says the sign-ins are done, Claude runs the playbook again,
   over Tailscale. The build is not finished until this run clones the repos
   and no longer prints the "still signed out" message.

The playbook detects only the GitHub and Tailscale sign-ins. Ask the user to
confirm the Claude, Resend, AWS and T3 Connect ones.

Before `terraform destroy`, go through **Teardown** in `README.md` with the
user and get a clear yes.
