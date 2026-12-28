# Redmine Automated Status Transitions

Changes the status of an issue automatically when somebody updates it. For
example, a reply to an issue in Feedback can move it back to In Progress.

The rules are managed by administrators under **Administration → Status
Automations**. There are none after installing, so nothing changes until you add
one.

## Rules

Each rule says: when an issue of this project and tracker, in this status, is
updated in this way, by this person, move it to that status.

| Field | Choices |
|---|---|
| Project | One project, or all of them |
| Include subprojects | Shown when one project is picked. Tick it to cover the projects under it as well, at every level |
| Tracker | One tracker, or all of them |
| Current status | The status the issue has before the update |
| New status | The status the rule gives it |
| Trigger | A note is added, a file is added, the assignee changes, or any update (a note, a file or a change to any field other than the status) |
| Triggered by | Anyone, the issue's author, anyone except the author, the assignee, anyone except the assignee, anyone with one of the roles you pick, or anyone except those roles |
| Active | Untick to pause a rule without deleting it |

The assignee is the one before the update, directly or through a group.

Roles are the ones the user has in the issue's project. Somebody with several roles
counts as having each of them. On public projects, people who are not members have
the role Non member, or Anonymous if they are not signed in. Being an administrator
does not count as a role.

If several rules fit the same update, only the first one in the list is applied.
Drag them to change the order. A change made by a rule never triggers another
rule.

The new status is saved together with the update that triggered it, so it shows in
the same history entry, under the name of the user who made the update, and in the
same notification.

### Options

All are off by default.

| Option | When ticked |
|---|---|
| Ignore workflow rules | The status changes even if the workflow does not let the user make this transition, or if the new status requires fields that are empty |
| Ignore user permissions | The status changes even if the user can add notes but cannot edit the issue |
| Replace a status set in the same update | If the user also changes the status, the rule's status is used. Otherwise the user's choice is kept |
| Count private notes | Private notes, and files added with them, also trigger the rule. The status change is public, see below |
| Ignore consecutive updates by the same user | Nothing happens if the user also made the previous update (or opened the issue, if nobody has updated it since) |

"Ignore workflow rules" and "Ignore user permissions" are
independent. A user who can only add notes, and has no transitions in the
workflow, needs both.

With "Count private notes", the note stays private but the status change does not.
Redmine puts any change saved along with a private note in a public history entry of
its own, under the name of the note's author, and notifies it like any other update.
On a project that customers can see, they learn that somebody did something on their
issue, though not what the note says. Leave the option off there.

### Limits

These hold whatever the options:

* The new status must be used in the tracker's workflow. Otherwise the issue would
  be left in a status with no way out. The list warns about rules that can never
  apply for this reason.
* An issue that is blocked or has open subtasks is not closed, and an issue whose
  parent or target version is closed is not reopened, as in Redmine itself.

## What counts as an update

Rules run when the issue is saved, so they cover the edit form, bulk edit, the REST
API, replies by email, and plugins that update issues, such as
[redmine_easy_notes](https://github.com/joaoperfig/redmine_easy_notes) and
[redmine_mcp_plugin](https://github.com/joaoperfig/redmine_mcp_plugin).

Not covered:

* new issues, which already get their status when they are created
* changes Redmine makes on its own, such as recalculating a parent issue's dates
* files that arrive by email, which Redmine attaches after saving. The note in the
  same email does count

## Replacing redmine_issue_feedback

[redmine_issue_feedback](https://github.com/thorin/redmine_issue_feedback) moved
issues from Feedback to In Progress when somebody other than the last person to
update them did so, and does not run on current versions of Redmine. The
equivalent rule is:

* Project: all, Tracker: all, Current status: Feedback, New status: In Progress
* Trigger: a note is added (or any update, which is closer to the original)
* Triggered by: anyone except roles..., with the roles that had the original's
  "Don't update status" permission
* Ticked: Ignore workflow rules, Ignore user permissions, Ignore consecutive
  updates by the same user

## Requirements

Redmine 7.0 or later. Earlier versions are untested.

## Install

From the root of Redmine:

```
git clone https://github.com/joaoperfig/redmine_automated_status_transitions.git plugins/redmine_automated_status_transitions
bundle exec rake redmine:plugins:migrate RAILS_ENV=production
```

Then restart Redmine.

To update, pull the new version and run the same migrate command, then restart.

To uninstall, remove the table first, then the directory, and restart. This
deletes the rules but leaves every issue as it is.

```
bundle exec rake redmine:plugins:migrate NAME=redmine_automated_status_transitions VERSION=0 RAILS_ENV=production
```

## Tests

```
bundle exec rake redmine:plugins:test NAME=redmine_automated_status_transitions RAILS_ENV=test
```

## Licence

GPL v2, see [LICENSE](LICENSE). The robot icon is from
[Tabler Icons](https://tabler.io/icons/icon/robot), MIT.
