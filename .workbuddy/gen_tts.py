import asyncio
import edge_tts

WORDS = [
    ("Pulsar", "帕尔萨"),
    ("jetlinks", "杰特林克斯"),
    ("Things Board", "辛斯博德"),
    ("Netty", "内蒂"),
    ("Nacos", "纳扣斯"),
    ("Sentinel", "森提诺"),
    ("Seata", "西塔"),
    ("Gateway", "盖特威"),
    ("Harbor", "哈勃"),
    ("container d", "康泰纳迪"),
    ("F sync", "艾弗辛克"),
    ("Event Bus", "伊文特巴斯"),
    ("operator cache", "奥普瑞特卡什"),
    ("T D engine", "T D 引擎"),
    ("Aggregation Service", "阿格瑞给申瑟维斯"),
    ("Dominator", "多米内特"),
    ("Coap", "扣艾普"),
    ("Modbus", "莫德巴斯"),
    ("Lang Chain", "朗切恩"),
    ("Agent", "艾真特"),
]

parts = ["英文术语读音卡，二十个词。每个念三遍：英文、中文谐音、英文。跟着念，不要只看。"]
for i, (en, zh) in enumerate(WORDS, 1):
    parts.append(f"第{i}个。{en}。{zh}。{en}。")
parts.append("下面从头再过一遍，只念英文，这次你跟着出声念。")
for en, _ in WORDS:
    parts.append(f"{en}。")
parts.append("念完了。段库里的其他英文词，能拆字母的就拆字母念，能说中文的就说中文，剩下的都在这一张卡里。")

text = "".join(parts)


async def main():
    c = edge_tts.Communicate(text, "zh-CN-XiaoxiaoNeural", rate="-12%")
    await c.save(r"D:\demo\iot-sre-delivery-sops\05-Interview-Prep\读音卡-英文术语-20词.mp3")


asyncio.run(main())
print("chars=", len(text))
