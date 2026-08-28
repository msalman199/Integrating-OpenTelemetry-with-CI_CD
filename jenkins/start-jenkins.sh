#!/bin/bash
set -e
export JENKINS_HOME="$HOME/otel-lab/jenkins/jenkins_home"
mkdir -p "$JENKINS_HOME"
nohup java -jar jenkins.war --httpPort=8080 > jenkins.log 2>&1 &
echo $! > jenkins.pid
echo "Jenkins starting with PID $(cat jenkins.pid). Log: jenkins.log"
