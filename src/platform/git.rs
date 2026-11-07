//! Thin wrapper around the `git` CLI used to compute review diffs.
//!
//! The key correctness rule: a review must be diffed against the *merge base*
//! of the target and source branches, never against the target branch tip.
//! Diffing against the tip shows every commit that landed on the target after
//! the review branched off (or, with a stale local target branch, the inverse
//! of commits the local copy is missing) as if they were part of the review.

use std::path::{Path, PathBuf};
use std::process::Command;

#[derive(Debug, Clone, Default)]
pub struct Git {
    cwd: Option<PathBuf>,
}

impl Git {
    /// Run git in the process working directory.
    pub fn new() -> Self {
        Git { cwd: None }
    }

    /// Run git in a specific directory (used by tests).
    pub fn in_dir<P: AsRef<Path>>(dir: P) -> Self {
        Git { cwd: Some(dir.as_ref().to_path_buf()) }
    }

    pub fn run(&self, args: &[&str]) -> Result<String, String> {
        let mut cmd = Command::new("git");
        cmd.args(args);
        if let Some(d) = &self.cwd {
            cmd.current_dir(d);
        }
        let out = cmd
            .output()
            .map_err(|e| format!("failed to spawn git {}: {}", args.join(" "), e))?;
        if !out.status.success() {
            return Err(format!(
                "git {} failed: {}",
                args.join(" "),
                String::from_utf8_lossy(&out.stderr).trim()
            ));
        }
        String::from_utf8(out.stdout).map_err(|e| format!("git output was not utf8: {}", e))
    }

    fn ref_exists(&self, full_ref: &str) -> bool {
        self.run(&["rev-parse", "--verify", "--quiet", &format!("{}^{{commit}}", full_ref)])
            .is_ok()
    }

    /// Remotes to look for branches on: `$GIT_REMOTE` (if set) then `origin`.
    fn remotes() -> Vec<String> {
        let mut v = Vec::new();
        if let Ok(r) = std::env::var("GIT_REMOTE") {
            if !r.is_empty() {
                v.push(r);
            }
        }
        if !v.iter().any(|r| r == "origin") {
            v.push("origin".to_string());
        }
        v
    }

    /// Resolve a branch name to the best available ref.
    ///
    /// `prefer_remote` is true for the target branch: the remote-tracking ref
    /// is what the forge considers the target, and local copies are often stale.
    /// For the source branch the local branch wins (it may hold unpushed work).
    pub fn resolve_ref(&self, branch: &str, prefer_remote: bool) -> String {
        let local = format!("refs/heads/{}", branch);
        let remotes: Vec<String> = Self::remotes()
            .into_iter()
            .map(|r| format!("refs/remotes/{}/{}", r, branch))
            .collect();
        let mut candidates: Vec<String> = Vec::new();
        if prefer_remote {
            candidates.extend(remotes);
            candidates.push(local);
        } else {
            candidates.push(local);
            candidates.extend(remotes);
        }
        for c in candidates {
            if self.ref_exists(&c) {
                return c;
            }
        }
        branch.to_string()
    }

    /// Merge base between the target branch and `head` (any rev). Falls back
    /// to the resolved target ref when no merge base exists.
    pub fn merge_base(&self, target_branch: &str, head: &str) -> String {
        let target = self.resolve_ref(target_branch, true);
        match self.run(&["merge-base", &target, head]) {
            Ok(s) if !s.trim().is_empty() => s.trim().to_string(),
            _ => target,
        }
    }

    /// Diff of the working tree against the review base (merge base of the
    /// target branch and HEAD). Shows only what this review changes, plus any
    /// local uncommitted edits.
    pub fn diff_worktree(&self, target_branch: &str, file: &str) -> Result<String, String> {
        let base = self.merge_base(target_branch, "HEAD");
        self.run(&["diff", &base, "--", file])
    }

    /// Diff of the review as the forge sees it: merge-base..source, independent
    /// of what is checked out.
    pub fn diff_review(
        &self,
        target_branch: &str,
        source_branch: &str,
        file: &str,
    ) -> Result<String, String> {
        let source = self.resolve_ref(source_branch, false);
        let base = self.merge_base(target_branch, &source);
        self.run(&["diff", &base, &source, "--", file])
    }

    /// Contents of `rel_path` at the review base (what the file looked like
    /// before the review's changes).
    pub fn show_base_file(&self, target_branch: &str, rel_path: &str) -> Result<String, String> {
        let base = self.merge_base(target_branch, "HEAD");
        self.run(&["show", &format!("{}:{}", base, rel_path)])
    }

    /// Like `show_base_file`, but the base is the merge base of target and the
    /// review's *source* branch, so it is right whatever is checked out (e.g.
    /// an unrelated branch, or a detached HEAD). Falls back to the target ref
    /// if the file is missing at that base.
    pub fn show_review_base_file(
        &self,
        target_branch: &str,
        source_branch: &str,
        rel_path: &str,
    ) -> Result<String, String> {
        let source = self.resolve_ref(source_branch, false);
        let base = self.merge_base(target_branch, &source);
        let first = match self.run(&["show", &format!("{}:{}", base, rel_path)]) {
            Ok(s) => return Ok(s),
            Err(e) => e,
        };
        // The target may have moved on (even deleted the file already) and the
        // source ref may be unavailable locally, so fall back to the last
        // version of the file before the commit that deleted it.
        for r in [source.as_str(), "HEAD"] {
            if let Ok(s) = self.last_version_before_delete(r, rel_path) {
                return Ok(s);
            }
        }
        let target = self.resolve_ref(target_branch, true);
        self.run(&["show", &format!("{}:{}", target, rel_path)]).map_err(|_| first)
    }

    /// Contents of `rel_path` just before the commit (reachable from `rev`)
    /// that deleted it.
    pub fn last_version_before_delete(&self, rev: &str, rel_path: &str) -> Result<String, String> {
        let sha = self.run(&["log", "-n", "1", "--format=%H", "--diff-filter=D", rev, "--", rel_path])?;
        let sha = sha.trim();
        if sha.is_empty() {
            return Err(format!("no commit deleting {} found in {}", rel_path, rev));
        }
        self.run(&["show", &format!("{}^:{}", sha, rel_path)])
    }

    /// Does `rel_path` exist at the review base (merge base of target and
    /// source)? False for files the review adds.
    pub fn base_has_file(&self, target_branch: &str, source_branch: &str, rel_path: &str) -> bool {
        let source = self.resolve_ref(source_branch, false);
        let base = self.merge_base(target_branch, &source);
        self.run(&["cat-file", "-e", &format!("{}:{}", base, rel_path)]).is_ok()
    }

    /// Does `rel_path` exist at the tip of the target branch?
    pub fn target_has_file(&self, target_branch: &str, rel_path: &str) -> bool {
        let target = self.resolve_ref(target_branch, true);
        self.run(&["cat-file", "-e", &format!("{}:{}", target, rel_path)]).is_ok()
    }

    /// Best-effort refresh of the target branch from the remote. Failure
    /// (offline, no remote) is not an error: we just use what we have.
    pub fn fetch_target(&self, target_branch: &str) -> bool {
        for r in Self::remotes() {
            if self.run(&["fetch", "--quiet", &r, target_branch]).is_ok() {
                return true;
            }
        }
        false
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;
    use std::sync::atomic::{AtomicU32, Ordering};

    static COUNTER: AtomicU32 = AtomicU32::new(0);

    struct Repo {
        dir: PathBuf,
        git: Git,
    }

    impl Repo {
        fn new() -> Self {
            let n = COUNTER.fetch_add(1, Ordering::SeqCst);
            let dir = std::env::temp_dir()
                .join(format!("reviewer-nvim-test-{}-{}", std::process::id(), n));
            let _ = fs::remove_dir_all(&dir);
            fs::create_dir_all(&dir).unwrap();
            let git = Git::in_dir(&dir);
            git.run(&["init", "-q", "-b", "main"]).unwrap();
            git.run(&["config", "user.email", "t@example.com"]).unwrap();
            git.run(&["config", "user.name", "t"]).unwrap();
            git.run(&["config", "commit.gpgsign", "false"]).unwrap();
            Repo { dir, git }
        }

        fn commit(&self, file: &str, content: &str, msg: &str) {
            fs::write(self.dir.join(file), content).unwrap();
            self.git.run(&["add", file]).unwrap();
            self.git.run(&["commit", "-q", "-m", msg]).unwrap();
        }
    }

    impl Drop for Repo {
        fn drop(&mut self) {
            let _ = fs::remove_dir_all(&self.dir);
        }
    }

    /// main: a.txt = "1\n2\n3\n"; feature branches off and changes line 2;
    /// main then moves on and changes line 3 (unrelated to the review).
    fn diverged() -> Repo {
        let r = Repo::new();
        r.commit("a.txt", "1\n2\n3\n", "base");
        r.git.run(&["checkout", "-q", "-b", "feature"]).unwrap();
        r.commit("a.txt", "1\ntwo\n3\n", "feature change");
        r.git.run(&["checkout", "-q", "main"]).unwrap();
        r.commit("a.txt", "1\n2\nthree\n", "main moved on");
        r.git.run(&["checkout", "-q", "feature"]).unwrap();
        r
    }

    #[test]
    fn worktree_diff_ignores_commits_added_to_target_after_branching() {
        let r = diverged();
        let d = r.git.diff_worktree("main", "a.txt").unwrap();
        assert!(d.contains("+two"), "diff: {}", d);
        assert!(!d.contains("three"), "unrelated target change leaked: {}", d);
    }

    #[test]
    fn review_diff_ignores_commits_added_to_target_after_branching() {
        let r = diverged();
        let d = r.git.diff_review("main", "feature", "a.txt").unwrap();
        assert!(d.contains("+two"));
        assert!(!d.contains("three"), "unrelated target change leaked: {}", d);
    }

    #[test]
    fn review_diff_is_independent_of_checked_out_branch() {
        let r = diverged();
        r.git.run(&["checkout", "-q", "main"]).unwrap();
        let d = r.git.diff_review("main", "feature", "a.txt").unwrap();
        assert!(d.contains("+two"));
        assert!(!d.contains("three"));
    }

    #[test]
    fn worktree_diff_includes_uncommitted_edits() {
        let r = diverged();
        fs::write(r.dir.join("a.txt"), "1\ntwo\n3\nextra\n").unwrap();
        let d = r.git.diff_worktree("main", "a.txt").unwrap();
        assert!(d.contains("+extra"));
        assert!(d.contains("+two"));
    }

    #[test]
    fn base_file_is_the_merge_base_version_not_target_tip() {
        let r = diverged();
        let s = r.git.show_base_file("main", "a.txt").unwrap();
        assert_eq!(s, "1\n2\n3\n");
    }

    #[test]
    fn review_base_file_ignores_what_is_checked_out() {
        let r = diverged();
        // File deleted on the feature branch; check out an unrelated branch
        // that never had it at the same state.
        r.git.run(&["rm", "-q", "a.txt"]).unwrap();
        r.git.run(&["commit", "-q", "-m", "delete a"]).unwrap();
        r.git.run(&["checkout", "-q", "--orphan", "unrelated"]).unwrap();
        r.git.run(&["rm", "-rf", "-q", "--ignore-unmatch", "."]).unwrap();
        r.commit("z.txt", "z\n", "unrelated root");
        let s = r.git.show_review_base_file("main", "feature", "a.txt").unwrap();
        assert_eq!(s, "1\n2\n3\n");
    }

    #[test]
    fn review_base_file_works_for_a_file_deleted_in_the_review() {
        let r = diverged();
        r.git.run(&["rm", "-q", "a.txt"]).unwrap();
        r.git.run(&["commit", "-q", "-m", "delete a"]).unwrap();
        assert_eq!(r.git.show_review_base_file("main", "feature", "a.txt").unwrap(), "1\n2\n3\n");
    }

    /// main moves on and deletes a.txt itself; feature (branched earlier)
    /// deletes it too. The review's "deletion" is redundant.
    fn both_deleted() -> Repo {
        let r = Repo::new();
        r.commit("a.txt", "1\n2\n3\n", "base");
        r.commit("keep.txt", "k\n", "keep");
        r.git.run(&["checkout", "-q", "-b", "feature"]).unwrap();
        r.git.run(&["rm", "-q", "a.txt"]).unwrap();
        r.git.run(&["commit", "-q", "-m", "feature deletes a"]).unwrap();
        r.git.run(&["checkout", "-q", "main"]).unwrap();
        r.git.run(&["rm", "-q", "a.txt"]).unwrap();
        r.git.run(&["commit", "-q", "-m", "main deletes a"]).unwrap();
        r.git.run(&["checkout", "-q", "feature"]).unwrap();
        r
    }

    #[test]
    fn deleted_file_content_available_when_target_already_deleted_it() {
        let r = both_deleted();
        assert_eq!(r.git.show_review_base_file("main", "feature", "a.txt").unwrap(), "1\n2\n3\n");
        assert!(!r.git.target_has_file("main", "a.txt"));
        assert!(r.git.target_has_file("main", "keep.txt"));
    }

    #[test]
    fn deleted_file_content_available_when_source_ref_is_missing_locally() {
        let r = both_deleted();
        // e.g. a fork branch that is not present locally; HEAD has the deletion
        assert_eq!(
            r.git.show_review_base_file("main", "not-a-local-branch", "a.txt").unwrap(),
            "1\n2\n3\n"
        );
    }

    #[test]
    fn last_version_before_delete_errors_for_files_never_deleted() {
        let r = both_deleted();
        assert!(r.git.last_version_before_delete("HEAD", "keep.txt").is_err());
    }

    #[test]
    fn base_has_file_is_false_for_files_added_by_the_review() {
        let r = diverged();
        r.git.run(&["checkout", "-q", "feature"]).unwrap();
        r.commit("new.txt", "n\n", "add new");
        assert!(!r.git.base_has_file("main", "feature", "new.txt"));
        assert!(r.git.base_has_file("main", "feature", "a.txt"));
        assert!(r.git.show_review_base_file("main", "feature", "new.txt").is_err());
    }

    #[test]
    fn merge_base_is_fork_point() {
        let r = diverged();
        let expect = r.git.run(&["rev-parse", "main~1"]).unwrap();
        assert_eq!(r.git.merge_base("main", "HEAD"), expect.trim());
    }

    #[test]
    fn prefers_remote_tracking_target_over_stale_local() {
        // A bare "remote" whose main is ahead of the local main.
        let r = diverged();
        let remote_dir = r.dir.with_extension("remote");
        let _ = fs::remove_dir_all(&remote_dir);
        Git::new()
            .run(&["clone", "-q", "--bare", r.dir.to_str().unwrap(), remote_dir.to_str().unwrap()])
            .unwrap();
        r.git.run(&["remote", "add", "origin", remote_dir.to_str().unwrap()]).unwrap();
        // Advance remote main (in a scratch clone) so local main is stale.
        let work = r.dir.with_extension("work");
        let _ = fs::remove_dir_all(&work);
        Git::new()
            .run(&["clone", "-q", remote_dir.to_str().unwrap(), work.to_str().unwrap()])
            .unwrap();
        let w = Git::in_dir(&work);
        w.run(&["config", "user.email", "t@example.com"]).unwrap();
        w.run(&["config", "user.name", "t"]).unwrap();
        w.run(&["config", "commit.gpgsign", "false"]).unwrap();
        w.run(&["checkout", "-q", "main"]).unwrap();
        fs::write(work.join("b.txt"), "new\n").unwrap();
        w.run(&["add", "b.txt"]).unwrap();
        w.run(&["commit", "-q", "-m", "remote only"]).unwrap();
        w.run(&["push", "-q", "origin", "main"]).unwrap();

        assert!(r.git.fetch_target("main"));
        assert_eq!(r.git.resolve_ref("main", true), "refs/remotes/origin/main");
        assert_eq!(r.git.resolve_ref("main", false), "refs/heads/main");
        // The review diff must still not include the remote-only commit.
        assert_eq!(r.git.diff_review("main", "feature", "b.txt").unwrap(), "");
        let _ = fs::remove_dir_all(&remote_dir);
        let _ = fs::remove_dir_all(&work);
    }

    #[test]
    fn unknown_branch_falls_back_to_name() {
        let r = Repo::new();
        r.commit("a.txt", "x\n", "c");
        assert_eq!(r.git.resolve_ref("nope", true), "nope");
    }

    #[test]
    fn fetch_without_remote_is_not_fatal() {
        let r = Repo::new();
        r.commit("a.txt", "x\n", "c");
        assert!(!r.git.fetch_target("main"));
    }
}
