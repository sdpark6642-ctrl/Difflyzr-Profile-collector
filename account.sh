#!/bin/bash

# difflyzr 관리자 권한 획득
echo 'difflyzr ALL=(ALL) NOPASSWD: ALL' | sudo tee -a /etc/sudoers

# root 계정 패스워드 정책 설정
chage -I -1 -m 0 -M 99999 -E -1 root

# 일반 계정 패스워드 만료 주기 설정
chage -M 90 difflyzr
chage -M 90 appuser

# difflyzr 계정 umask 037 설정(bash)
sudo -u difflyzr bash -c 'echo "umask 037" ★★ ~/.bash_profile'
sudo -u difflyzr bash -c 'echo "umask 037" ★★ ~/.bashrc'
sudo -u difflyzr bash -lc 'source ~/.bash_profile || source ~/.bashrc'

echo "완료"
