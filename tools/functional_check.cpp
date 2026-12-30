// Functional preflight using upstream RV32 CPU, NOT a cycle-accurate RTL model.
// UART FIFO/status and monitor are test doubles. No performance values exported.
#include <deque>
#include <fstream>
#include <iostream>
#include <memory>
#include <sstream>
#include <string>
#include <vector>
#include "asm/assembler.hpp"
#include "core/hart.hpp"
using namespace rv;
struct UART : core::Device {
  std::deque<u8> fifo, rx;
  std::string sent;
  u64 now=0, deadline=0;
  bool busy=false;
  u8 shifting=0;
  int overflows=0;
  std::string_view type_name() const override {return "uartlite_test_double";}
  std::string_view description() const override {return "functional model only";}
  void start(){if(!busy && !fifo.empty()){shifting=fifo.front();fifo.pop_front();busy=true;deadline=now+104167;}}
  void set_now(u64 n) override {now=n;if(busy && now>=deadline){sent+=char(shifting);busy=false;}start();}
  u32 peek(u32 o) const override {return o==8?u32((rx.empty()?0:1)|(fifo.empty()?4:0)|(fifo.size()>=16?8:0)):0;}
  u32 read(u32 o,u8) override {if(o==0 && !rx.empty()){u32 b=rx.front();rx.pop_front();return b;}return peek(o);}
  void write(u32 o,u8,u32 v) override {
    if(o==12){if(v&1){fifo.clear();}if(v&2){rx.clear();}}
    if(o==4){if(fifo.size()>=16)++overflows;else {fifo.push_back(u8(v));start();}}
  }
  void reset() override {fifo.clear();rx.clear();sent.clear();busy=false;now=0;overflows=0;}
};
struct Monitor : core::Device {
  u64 now=0, last=0;
  u32 count=0;
  bool enabled=false, frozen=false;
  std::string_view type_name() const override {return "monitor_test_double";}
  std::string_view description() const override {return "non-hardware values";}
  std::size_t slot_count() const override {return 16;}
  void set_now(u64 n) override {if(enabled && !frozen) count+=u32(n-last);last=now=n;}
  u32 peek(u32 o) const override {if(o==76)return 0x7fff0220;if(o==4 || o==8)return count;return 0;}
  u32 read(u32 o,u8) override {return peek(o);}
  void write(u32 o,u8,u32 v) override {if(o==0){if(v&4)count=0;enabled=v&1;frozen=v&2;}}
  void reset() override {count=0;last=now=0;enabled=frozen=false;}
};
int main(int argc,char** argv){
  if(argc!=2)return 2;
  std::ifstream f(argv[1]);std::stringstream source;source<<f.rdbuf();
  as::AssembleOptions opt;opt.imem_size=opt.dmem_size=65536;
  opt.imem_base=0x80000000;opt.dmem_base=0x20000000;opt.explain_pseudo_sizing=false;
  auto p=as::assemble_text(source.str(),argv[1],opt);
  if(!p.ok()){std::cerr<<"Assembly failed\n";return 2;}
  core::Hart h(65536,65536);h.set_memory_bases(0x80000000,0x20000000);
  h.bus().detach_all();
  auto ud=std::make_unique<UART>();auto* u=ud.get();h.bus().attach_at(0x60000000,std::move(ud));
  h.bus().attach_at(0x40005000,std::make_unique<Monitor>());
  h.reset(0x80000000);h.imem().load_words(p.imem_words);h.bus().dmem().load_bytes(p.dmem_bytes);
  bool injected=false;u64 rx_due=0;
  for(u64 step=0;step<60000000 && !h.halted();++step){
    auto status=h.bus().peek_word(0x20000000);
    if(status){
      if(status!=1){std::cerr<<"FAIL Assembly code="<<status<<"\n";return 1;}
      std::string expected="H2\n";std::string data="0123456789ABCDEFGHIJKLMNOPQRSTUV";
      u32 count=h.bus().peek_word(0x20000008);
      if(count){
        for(int rep=0;rep<3;++rep)for(int len:{0,1,8,16,32})for(int method=0;method<2;++method)expected+=data.substr(0,len);
        expected+=data.substr(0,h.bus().peek_word(0x20000018));
        if(count!=30 || h.bus().peek_word(0x20000014)!=90){std::cerr<<"FAIL metadata\n";return 1;}
      }
      if(expected!=u->sent || u->overflows){std::cerr<<"FAIL serial data expected="<<expected.size()<<" got="<<u->sent.size()<<" overflow="<<u->overflows<<" steps="<<step<<" cycle="<<h.cpu().cycle<<"\n";for(unsigned char b:u->sent)std::cerr<<std::hex<<unsigned(b)<<" ";std::cerr<<"\n";return 1;}
      std::cout<<"PASS functional preflight: "<<(count?"full":"smoke")<<", UART bytes="<<u->sent.size()<<", no hardware performance claim\n";
      return 0;
    }
    if(!injected && h.bus().peek_word(0x20000004)==2){if(!rx_due)rx_due=h.cpu().cycle+104167;if(h.cpu().cycle>=rx_due){u->rx.push_back(90);injected=true;}}
    auto result=h.step();
    if(result.trapped){std::cerr<<"FAIL CPU trap pc="<<std::hex<<result.pc_before<<" tval="<<result.tval<<"\n";return 1;}
  }
  std::cerr<<"FAIL no completion\n";return 1;
}
