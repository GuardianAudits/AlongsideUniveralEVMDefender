# Check if the current branch is main
current_branch=$(git rev-parse --abbrev-ref HEAD)
if [[ "$current_branch" != "main" ]]; then
  echo "You are not on the main branch. Please switch to the main branch before running this script."
  exit 1
fi
git fetch
git pull
git checkout main
# Check if git status is empty
if [[ -n $(git status --porcelain) ]]; then
  echo "Working directory is not clean. Please commit or stash your changes."
  exit 1
fi
cd child-a 
git init
git remote add origin https://github.com/Alongside-Finance/universal-contracts.git
git add .
git rm --cached sync.sh
git commit -m "sync"
git push origin main --force
rm -rf .git