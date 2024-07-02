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