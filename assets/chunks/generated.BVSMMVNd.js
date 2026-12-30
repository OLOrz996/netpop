const e={version:"1.23.13",base:"/netpop/",history:["1.2.0","1.1.3","1.1.2","1.1.1","1.1.0","1.0.0"],template:`# 替换双引号内的整段内容，保留 & 后的名称。也可不改模板，在同目录 .env 中设置同名变量。
# 前两项分别填不同的随机十六进制密码。第三项填对外域名或 IP，省略端口表示 HTTPS 443。
# 例如使用反向代理填 center.example.com，直连默认映射填 192.168.1.10:8443。
# 更改 Web 宿主端口时同步修改 NETPOP_HOST 和 ports，例如 center.example.com:10443 和 "0.0.0.0:10443:8443"。
x-netpop:
  MYSQL_ROOT_PASSWORD: &mysql_root_password "\${MYSQL_ROOT_PASSWORD:?required}"
  MYSQL_PASSWORD: &mysql_password "\${MYSQL_PASSWORD:?required}"
  NETPOP_HOST: &host "\${NETPOP_HOST:-localhost:8443}"

name: netpop-center

services:
  mysql:
    image: "\${NETPOP_MYSQL_IMAGE:-mysql:8.4}"
    restart: unless-stopped
    environment:
      MYSQL_DATABASE: netpop
      MYSQL_USER: netpop
      MYSQL_PASSWORD: *mysql_password
      MYSQL_ROOT_PASSWORD: *mysql_root_password
      MYSQL_ROOT_HOST: localhost
    volumes:
      - "\${NETPOP_DATA_DIR:-./data}/mysql:/var/lib/mysql"
    networks: [database]
    healthcheck:
      test: ["CMD-SHELL", "MYSQL_PWD=$$MYSQL_PASSWORD mysql --protocol=TCP -h127.0.0.1 -unetpop netpop -Nse 'SELECT 1'"]
      interval: 5s
      timeout: 3s
      start_period: 40s
      retries: 20

  center:
    image: olorz/netpop-center:\${NETPOP_VERSION:-1.23.13}
    pull_policy: missing
    restart: unless-stopped
    user: "0:0"
    read_only: true
    cap_drop: [ALL]
    cap_add: [SETUID, SETGID, KILL, CHOWN, DAC_OVERRIDE, FOWNER, SETPCAP]
    security_opt: ["no-new-privileges:true"]
    depends_on:
      mysql:
        condition: service_healthy
    networks: [default, database]
    logging:
      driver: local
      options: {max-size: "1m", max-file: "1", compress: "false"}
    environment:
      NETPOP_MYSQL_PASSWORD: *mysql_password
      NETPOP_HOST: *host
      NETPOP_CONTROL_HOST: "\${NETPOP_CONTROL_HOST:-}"
    volumes:
      - /etc/ssl/certs:/etc/ssl/certs:ro
      - "\${NETPOP_DATA_DIR:-./data}/center:/data"
    ports:
      - "0.0.0.0:8443:8443"
      - "0.0.0.0:9445:9445"
    healthcheck:
      test: ["CMD", "/netpop-center", "healthcheck"]
      interval: 15s
      timeout: 5s
      start_period: 30s
      retries: 3

networks:
  database:
    internal: true
`,composeSHA256:"fb3f42a8032123c334d4ab5dc7849c80dd5652c7090b647532b872f7b4949a6d",installerSHA256:"a39ce386a335ed0cabb63fd7d8a8f43399665e7880269315f4daa62f0bf725ad"};export{e as r};
